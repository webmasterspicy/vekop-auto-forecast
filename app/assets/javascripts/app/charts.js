// Shared chart helpers: number formatting, simple line charts rendered from a
// data-chart attribute, and PNG / PDF export of any chart canvas.
window.AF = window.AF || {};

(function ($, AF) {
  'use strict';

  AF.fmt = function (value, decimals) {
    if (value === null || value === undefined || value === '' || isNaN(value)) { return ''; }
    var v = Number(value);
    if (decimals === undefined) { decimals = Math.abs(v) >= 1000 ? 0 : 2; }
    var parts = v.toFixed(decimals).split('.');
    parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    return parts.join('.');
  };

  AF.baseOptions = function () {
    return {
      responsive: true,
      maintainAspectRatio: false,
      animation: { duration: 0 },
      legend: { position: 'bottom', labels: { boxWidth: 12 } },
      tooltips: {
        mode: 'index',
        intersect: false,
        callbacks: {
          label: function (item, data) {
            var ds = data.datasets[item.datasetIndex];
            if (item.yLabel === null || item.yLabel === undefined || isNaN(item.yLabel)) { return null; }
            return ds.label + ': ' + AF.fmt(item.yLabel);
          }
        }
      },
      scales: {
        xAxes: [{ gridLines: { display: false }, ticks: { autoSkip: true, maxTicksLimit: 18 } }],
        yAxes: [{ ticks: { callback: function (v) { return AF.fmt(v, 0); } } }]
      }
    };
  };

  AF.dataset = function (series) {
    return {
      label: series.label,
      data: series.data,
      borderColor: series.color,
      backgroundColor: series.color,
      fill: false,
      lineTension: 0,
      borderWidth: 2,
      pointRadius: series.pointRadius === undefined ? 2 : series.pointRadius,
      borderDash: series.dashed ? [6, 4] : [],
      spanGaps: false,
      dragData: false
    };
  };

  AF.lineChart = function (canvas, data) {
    var chart = new Chart(canvas.getContext('2d'), {
      type: 'line',
      data: { labels: data.labels, datasets: $.map(data.datasets, AF.dataset) },
      options: AF.baseOptions()
    });
    $(canvas).data('chart', chart);
    return chart;
  };

  // Copy the chart onto a white background (canvas is transparent).
  AF.chartImage = function (canvas) {
    var copy = document.createElement('canvas');
    copy.width = canvas.width;
    copy.height = canvas.height;
    var ctx = copy.getContext('2d');
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, copy.width, copy.height);
    ctx.drawImage(canvas, 0, 0);
    return copy.toDataURL('image/png');
  };

  AF.download = function (url, filename) {
    var link = document.createElement('a');
    link.href = url;
    link.download = filename;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  AF.exportPng = function (canvas) {
    var name = ($(canvas).data('filename') || 'chart') + '.png';
    AF.download(AF.chartImage(canvas), name);
  };

  AF.exportPdf = function (canvas) {
    var name = ($(canvas).data('filename') || 'chart') + '.pdf';
    var title = String($(canvas).data('title') || '');
    var doc = new window.jspdf.jsPDF({ orientation: 'landscape', unit: 'mm', format: 'a4' });
    var width = 267;
    var height = width * canvas.height / canvas.width;
    doc.setFontSize(14);
    doc.text(title, 15, 15);
    doc.setFontSize(8);
    doc.text('Auto-Forecast · exported ' + new Date().toISOString().slice(0, 16).replace('T', ' '), 15, 20);
    doc.addImage(AF.chartImage(canvas), 'PNG', 15, 25, width, Math.min(height, 175));
    doc.save(name);
  };

  $(document).on('click', '.js-export-png', function () {
    var canvas = $($(this).data('target'))[0];
    if (canvas) { AF.exportPng(canvas); }
  });

  $(document).on('click', '.js-export-pdf', function () {
    var canvas = $($(this).data('target'))[0];
    if (canvas) { AF.exportPdf(canvas); }
  });

  $(function () {
    $('canvas.js-line-chart').each(function () {
      AF.lineChart(this, $(this).data('chart'));
    });
  });
})(jQuery, window.AF);
