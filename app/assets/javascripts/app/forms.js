// Small page behaviours: forecast run progress polling and the seasonal
// indices grid toggle.
(function ($) {
  'use strict';

  // ---- Forecast run progress -------------------------------------------
  function pollRun($box) {
    $.getJSON($box.data('status-url')).done(function (run) {
      var pct = Math.max(run.progress, 3);
      $box.find('.js-run-bar').css('width', pct + '%').text(run.progress + '%');
      $box.find('.js-run-count').text(run.products_done + ' / ' + run.products_total);
      var css = { queued: 'default', running: 'info', finished: 'success', failed: 'danger' }[run.status];
      $box.find('.js-run-status').html('<span class="label label-' + css + '">' +
        run.status.charAt(0).toUpperCase() + run.status.slice(1) + '</span>');

      if (run.status === 'finished') {
        $box.find('.js-run-bar').removeClass('active');
        $box.find('.js-run-hint').text('');
        $box.find('.js-run-done').show();
        if (run.redirect_to) { window.location = run.redirect_to; }
      } else if (run.status === 'failed') {
        $box.find('.js-run-bar').removeClass('active').addClass('progress-bar-danger');
        $box.find('.js-run-error-text').text(run.error || '');
        $box.find('.js-run-error').show();
      } else {
        setTimeout(function () { pollRun($box); }, 1000);
      }
    }).fail(function () {
      setTimeout(function () { pollRun($box); }, 3000);
    });
  }

  $(function () {
    $('.js-run-progress').each(function () { pollRun($(this)); });

    // ---- Seasonal indices grid ------------------------------------------
    $(document).on('change', '.js-use-indices', function () {
      var $form = $(this).closest('form');
      $form.find('.js-indices-grid').toggle(this.checked);
      if (this.checked) { $form.find('select[name="seasonality_setting"]').val('seasonal'); }
    });
  });
})(jQuery);
