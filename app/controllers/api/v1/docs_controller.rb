module Api
  module V1
    # GET /api/v1/swagger – the OpenAPI 2.0 (Swagger) description of this API.
    class DocsController < BaseController
      skip_before_action :authenticate!

      def swagger
        send_file Rails.root.join("docs/api/swagger.yaml"), type: "application/x-yaml", disposition: "inline"
      end
    end
  end
end
