require "rails_helper"

RSpec.describe "Project page and API explorer" do
  describe "project and results page" do
    it "is public and presents the project, its result and the live algorithm test results" do
      get project_path

      expect(response).to have_http_status(:ok)
      body = response.body
      expect(body).to include(
        "Development of a cloud-based auto-forecasting prototype product built on a data platform and data-mining tools",
        "VEKOP-2.1.7-15", "Spicy Analytics Kft.",
        "evaluating the plan, scenarios and fine-tuning operations", "with developer assistance",
        "Forecasting module", "Reporting and export", "Plan comparison",
        "Forecasting approach", "Accuracy indicator", "Algorithm test results"
      )
      # the benchmark table, computed by the engine
      expect(body).to include("AIRPASS", "SYN-20", "Holt-Winters multiplicative", "candidate-selected", "manual planning")
      expect(body).to include("20 of 21 series get an automatic forecast")
    end

    it "is linked from the landing page and the footer" do
      get root_path

      expect(response.body.scan(%(href="#{project_path}")).size).to eq(2)
    end

    it "shows no funding-programme branding or images" do
      get project_path

      expect(response.body).not_to match(/<img|Széchenyi|European Union|Regional Development Fund/i)
    end
  end

  describe "API explorer" do
    let(:version) { PagesController::SWAGGER_UI_VERSION }

    it "is public, linked from the API documentation and loads the vendored Swagger UI on the API description" do
      get api_docs_path
      expect(response.body).to include(%(href="#{api_explorer_path}"))

      get api_explorer_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("/vendor/swagger-ui/#{version}/swagger-ui.css",
                                       "/vendor/swagger-ui/#{version}/swagger-ui-bundle.js",
                                       %(url: "#{api_v1_swagger_path}"), "Token token=YOUR_API_TOKEN")
    end

    it "ships Swagger UI with its licence" do
      dir = Rails.root.join("public/vendor/swagger-ui", version)

      %w[swagger-ui.css swagger-ui-bundle.js swagger-ui-standalone-preset.js LICENSE NOTICE].each do |file|
        expect(dir.join(file)).to exist
      end
      expect(dir.join("LICENSE").read).to include("Apache License")
    end
  end

  # A structural check of docs/api/swagger.yaml, which the explorer renders:
  # OpenAPI 2.0, every $ref resolves and every path parameter is declared.
  describe "API description" do
    let(:spec) { YAML.load_file(Rails.root.join("docs/api/swagger.yaml")) }

    def refs(node, found = [])
      case node
      when Hash then node.each { |key, value| key == "$ref" ? found << value : refs(value, found) }
      when Array then node.each { |value| refs(value, found) }
      end
      found
    end

    it "is OpenAPI 2.0 and every reference resolves" do
      expect(spec["swagger"]).to eq("2.0")
      expect(spec["basePath"]).to eq("/api/v1")

      refs(spec).uniq.each do |ref|
        expect(ref).to start_with("#/")
        target = ref.delete_prefix("#/").split("/").reduce(spec) { |node, key| node.is_a?(Hash) ? node[key] : nil }
        expect(target).to be_a(Hash), "#{ref} does not resolve"
      end
    end

    it "declares every path parameter and a response for every operation" do
      spec["paths"].each do |path, operations|
        operations.each do |verb, operation|
          declared = operation.fetch("parameters", []).select { |p| p["in"] == "path" }.map { |p| p["name"] }
          expect(declared).to match_array(path.scan(/\{(\w+)\}/).flatten), "#{verb.upcase} #{path}"
          expect(operation["responses"]).to be_present, "#{verb.upcase} #{path}"
        end
      end
    end
  end
end
