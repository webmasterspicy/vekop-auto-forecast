class PagesController < ApplicationController
  skip_before_action :authenticate_user!

  # swagger-ui-dist, vendored unchanged under public/vendor/swagger-ui/<version>/
  SWAGGER_UI_VERSION = "5.32.15".freeze

  def home; end

  def api; end

  def project
    @benchmark = AlgorithmBenchmark.report
  end

  def api_explorer
    @swagger_ui_path = "/vendor/swagger-ui/#{SWAGGER_UI_VERSION}"
  end
end
