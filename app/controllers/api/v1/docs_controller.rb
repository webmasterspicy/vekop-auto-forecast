module Api
  module V1
    class DocsController < BaseController
      skip_before_action :authenticate!

      def swagger
        send_file Rails.root.join("docs/api/swagger.yaml"), type: "application/x-yaml", disposition: "inline"
      end
    end
  end
end
