// Account pages: print the pro-forma invoice; on the period choice, select
// the radio button when its table row is clicked.
(function ($) {
  'use strict';

  $(document).on('click', '.js-print', function (e) {
    e.preventDefault();
    window.print();
  });

  $(document).on('click', '.period-choice tr[data-period]', function (e) {
    if ($(e.target).is('input, a')) { return; }
    $(this).find('input[type=radio]').prop('checked', true);
  });
}(jQuery));
