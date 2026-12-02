// Graphical planner on the product page.
//
// The chart shows the actuals, the engine forecast, the user's plan and the
// trend line of every trend-break segment. It works both ways:
//   chart -> numbers: dragging a plan point overwrites that month; dragging an
//                     end of a trend line re-derives the segment from the line;
//                     clicking a point in "trend break" mode sets/removes a break
//   numbers -> chart: editing the table updates the chart
// Every change is sent to the server, which recalculates the plan
// (ForecastEngine::Adjustment) and returns it; chart and table are redrawn.
(function ($, AF) {
  'use strict';

  var COLORS = { actual: '#1a1a1a', engine: '#999999', plan: '#d9534f', trend: '#8a1f11', breakLine: 'rgba(217,83,79,0.6)' };
  var HELP = {
    points: 'Drag the red plan points. The table below follows; edits in the table move the points.',
    'break': 'Click a forecast month on the chart (or tick the box in the table) to set or remove a trend break there.',
    trend: 'Drag either end of a dashed trend line; the months it covers are recalculated from the line. ' +
           'The first line is the trend of the whole forecast: moving it adds a trend break at its first month.'
  };

  // Vertical dashed line at every trend break.
  var breakMarkers = {
    afterDatasetsDraw: function (chart) {
      var breaks = chart.options.breakIndexes || [];
      if (!breaks.length) { return; }
      var ctx = chart.ctx;
      var xScale = chart.scales['x-axis-0'];
      var yScale = chart.scales['y-axis-0'];
      ctx.save();
      ctx.strokeStyle = COLORS.breakLine;
      ctx.setLineDash([4, 4]);
      ctx.lineWidth = 1;
      breaks.forEach(function (index) {
        var x = xScale.getPixelForValue(null, index);
        ctx.beginPath();
        ctx.moveTo(x, yScale.top);
        ctx.lineTo(x, yScale.bottom);
        ctx.stroke();
      });
      ctx.restore();
    }
  };

  function Planner($root) {
    this.$root = $root;
    this.url = $root.data('plan-url');
    this.editable = $root.data('editable') === true || $root.data('editable') === 'true';
    this.mode = 'points';
    this.canvas = $('#planner-chart')[0];
    this.$table = $('.js-plan-table tbody');
    this.bind();
    this.load();
  }

  Planner.prototype.load = function () {
    var self = this;
    $.getJSON(this.url).done(function (data) { self.render(data); });
  };

  Planner.prototype.save = function (payload) {
    var self = this;
    var $saving = $('.js-saving').text('Saving…');
    payload._method = 'patch';
    return $.ajax({ url: this.url, type: 'POST', data: payload, dataType: 'json' })
      .done(function (data) {
        $saving.text('Saved');
        self.render(data);
        setTimeout(function () { $saving.text(''); }, 1500);
      })
      .fail(function (xhr) {
        var message = (xhr.responseJSON && xhr.responseJSON.error) || 'The change could not be saved.';
        $saving.text('');
        alert(message);
        self.load();
      });
  };

  Planner.prototype.render = function (data) {
    this.data = data;
    this.historyLength = data.history.length;
    this.renderChart();
    this.renderTable();
    $('.js-plan-total').text(AF.fmt(data.totals.plan));
    $('.js-engine-total').text(AF.fmt(data.totals.engine));
  };

  Planner.prototype.labels = function () {
    return $.map(this.data.history, function (h) { return h.period; })
      .concat($.map(this.data.forecast, function (f) { return f.period; }));
  };

  Planner.prototype.datasets = function () {
    var data = this.data;
    var h = data.history.length;
    var pad = function (n) { var a = []; for (var i = 0; i < n; i++) { a.push(null); } return a; };
    var actual = $.map(data.history, function (x) { return x.value; }).concat(pad(data.forecast.length));
    var engine = pad(h).concat($.map(data.forecast, function (f) { return f.engine; }));
    // connect the engine forecast to the last actual
    if (h > 0 && data.forecast.length && data.forecast[0].engine !== null) { engine[h - 1] = data.history[h - 1].value; }
    var plan = pad(h).concat($.map(data.forecast, function (f) { return f.plan; }));

    // In "Trend line" mode the plan points are hidden (and dimmed) so the
    // trend-line handles underneath them can be grabbed.
    var trendMode = this.mode === 'trend';
    var sets = [
      $.extend(AF.dataset({ label: 'Actual', data: actual, color: COLORS.actual }), { dragData: false }),
      // no hit area: the engine line runs under plan points and trend handles
      $.extend(AF.dataset({ label: 'Engine forecast', data: engine, color: COLORS.engine, dashed: true, pointRadius: 0 }), {
        dragData: false, pointHitRadius: 0
      }),
      $.extend(AF.dataset({ label: 'Plan', data: plan, color: trendMode ? 'rgba(217,83,79,0.35)' : COLORS.plan, pointRadius: trendMode ? 0 : 4 }), {
        dragData: this.editable && this.mode === 'points',
        pointHoverRadius: trendMode ? 0 : 7,
        pointHitRadius: trendMode ? 0 : 1,
        role: 'plan'
      })
    ];

    var self = this;
    var addTrend = function (segment, label) {
      var from = h + self.indexOf(segment.from);
      var to = h + self.indexOf(segment.to);
      var line = pad(h + data.forecast.length);
      line[from] = segment.start_trend;
      line[to] = segment.end_trend;
      sets.push($.extend(AF.dataset({ label: label, data: line, color: COLORS.trend, dashed: true, pointRadius: trendMode ? 6 : 3 }), {
        spanGaps: true,
        dragData: self.editable && trendMode,
        role: 'trend',
        segment: segment,
        fromIndex: from,
        toIndex: to
      }));
    };
    // trend of the plan before the first break (the whole horizon without breaks)
    if (data.lead_trend) { addTrend(data.lead_trend, 'Trend'); }
    $.each(data.segments, function (_, segment) {
      if (!segment.is_break || segment.start_trend === null) { return; }
      addTrend(segment, 'Trend from ' + segment.from);
    });
    return sets;
  };

  Planner.prototype.indexOf = function (period) {
    for (var i = 0; i < this.data.forecast.length; i++) {
      if (this.data.forecast[i].period === period) { return i; }
    }
    return -1;
  };

  Planner.prototype.breakIndexes = function () {
    var h = this.historyLength;
    var list = [];
    $.each(this.data.forecast, function (i, f) { if (f.is_break) { list.push(h + i); } });
    return list;
  };

  Planner.prototype.renderChart = function () {
    var self = this;
    if (this.chart) {
      this.chart.data.labels = this.labels();
      this.chart.data.datasets = this.datasets();
      this.chart.options.breakIndexes = this.breakIndexes();
      this.chart.update(0);
      return;
    }

    var options = AF.baseOptions();
    options.legend = { display: false };
    options.breakIndexes = this.breakIndexes();
    options.dragData = true;
    options.dragX = false;
    options.dragDataRound = 2;
    options.onDragStart = function (e, element) {
      if (!self.editable) { return false; }
      var ds = self.chart.data.datasets[element._datasetIndex];
      if (ds.role === 'trend') {
        return element._index === ds.fromIndex || element._index === ds.toIndex;
      }
      return ds.role === 'plan' && element._index >= self.historyLength;
    };
    options.onDragEnd = function (e, datasetIndex, index, value) {
      self.onDragEnd(datasetIndex, index, value);
    };
    options.onClick = function (e) {
      if (!self.editable || self.mode !== 'break') { return; }
      var elements = self.chart.getElementsAtXAxis(e);
      if (!elements.length) { return; }
      var index = elements[0]._index - self.historyLength;
      if (index < 0 || index >= self.data.forecast.length) { return; }
      self.save({ op: 'toggle_break', period: self.data.forecast[index].period });
    };

    this.chart = new Chart(this.canvas.getContext('2d'), {
      type: 'line',
      data: { labels: this.labels(), datasets: this.datasets() },
      options: options,
      plugins: [breakMarkers]
    });
    $(this.canvas).data('chart', this.chart);
  };

  Planner.prototype.onDragEnd = function (datasetIndex, index, value) {
    var ds = this.chart.data.datasets[datasetIndex];
    if (ds.role === 'plan') {
      var f = this.data.forecast[index - this.historyLength];
      if (f) { this.save({ op: 'set_value', period: f.period, value: value }); }
    } else if (ds.role === 'trend') {
      this.save({
        op: 'set_trend',
        period: ds.segment.from,
        start_value: ds.data[ds.fromIndex],
        end_value: ds.data[ds.toIndex]
      });
    }
  };

  Planner.prototype.renderTable = function () {
    var self = this;
    var rows = $.map(this.data.forecast, function (f) {
      var $tr = $('<tr>').attr('data-period', f.period);
      if (f.is_break) { $tr.addClass('is-break'); }
      if (f.user !== null) { $tr.addClass('has-override'); }
      var segment = f.segment !== null && f.segment !== undefined ? self.data.segments[f.segment] : null;
      if (segment && segment.is_break) { $tr.addClass('in-segment'); }

      var $input = $('<input type="text" class="form-control plan-input js-plan-input">')
        .val(f.user === null ? '' : f.user)
        .attr('placeholder', AF.fmt(f.plan))
        .prop('disabled', !self.editable);
      var $break = $('<input type="checkbox" class="js-break">').prop('checked', f.is_break).prop('disabled', !self.editable);

      $tr.append($('<td>').text(f.period));
      $tr.append($('<td class="num">').text(f.engine === null ? '–' : AF.fmt(f.engine)));
      $tr.append($('<td class="num">').append($input));
      $tr.append($('<td class="text-center">').append($break));
      $tr.append($('<td class="num muted">').text(f.trend === null ? '' : AF.fmt(f.trend)));
      $tr.append($('<td class="num plan-col">').html('<strong>' + AF.fmt(f.plan) + '</strong>'));
      return $tr[0];
    });
    this.$table.empty().append(rows);
  };

  Planner.prototype.setMode = function (mode) {
    this.mode = mode;
    $('.js-mode').removeClass('active').filter('[data-mode="' + mode + '"]').addClass('active');
    $('.js-mode-help').text(HELP[mode]);
    if (this.data) { this.renderChart(); }
  };

  Planner.prototype.bind = function () {
    var self = this;
    $(document).on('click', '.js-mode', function () { self.setMode($(this).data('mode')); });
    this.$table.on('change', '.js-plan-input', function () {
      var period = $(this).closest('tr').data('period');
      self.save({ op: 'set_value', period: period, value: $(this).val() });
    });
    this.$table.on('keydown', '.js-plan-input', function (e) {
      // Enter commits the value; blurring fires the single "change" event.
      if (e.which === 13) { e.preventDefault(); $(this).blur(); }
    });
    this.$table.on('change', '.js-break', function () {
      self.save({ op: 'toggle_break', period: $(this).closest('tr').data('period') });
    });
    $(document).on('click', '.js-reset', function (e) {
      e.preventDefault();
      if (confirm('Remove all your values and trend breaks for this product?')) { self.save({ op: 'reset' }); }
    });
  };

  $(function () {
    var $root = $('.js-planner');
    if ($root.length) { AF.planner = new Planner($root); }
  });
})(jQuery, window.AF);
