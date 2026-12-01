class PagesController < ApplicationController
  skip_before_action :authenticate_user!

  # Swagger UI (swagger-ui-dist, Apache-2.0), vendored unchanged in public/vendor/swagger-ui/<version>/.
  SWAGGER_UI_VERSION = "5.32.15".freeze

  def home; end

  def api; end

  # The R&D project and its results, with the algorithm test report computed
  # live by the forecast engine (cached).
  def project
    @benchmark = AlgorithmBenchmark.report
  end

  # Interactive API explorer (Swagger UI) on the API description /api/v1/swagger.
  def api_explorer
    @swagger_ui_path = "/vendor/swagger-ui/#{SWAGGER_UI_VERSION}"
  end
end
