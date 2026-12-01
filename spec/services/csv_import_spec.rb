require "rails_helper"

RSpec.describe CsvImport do
  let(:full_user) { create(:user, :full) }
  let(:demo_user) { create(:user, :demo) }
  let(:scenario) { create(:scenario, user: full_user) }

  def import(content, scenario: self.scenario, user: scenario.user, **options)
    described_class.new(content, scenario: scenario, user: user, **options).call
  end

  def messages(outcome, severity = nil)
    issues = outcome.issues
    issues = issues.select { |issue| issue.severity == severity } if severity
    issues.map(&:message)
  end

  describe "a valid comma-separated file" do
    let(:content) do
      <<~CSV
        product_code,product_name,period,value,group_code
        P-1,Water 0.5l,2024-01,100,BEV
        P-1,Water 0.5l,2024-02,110.5,BEV
        P-1,Water 0.5l,2024-03,120,BEV
        P-2,Juice 1l,2024-01,50,
        P-2,Juice 1l,2024-02,55,
        P-2,Juice 1l,2024-03,60,
      CSV
    end

    it "is accepted with every row" do
      outcome = import(content)

      expect(outcome).not_to be_fatal
      expect(outcome.separator).to eq(",")
      expect(outcome.rows_total).to eq(6)
      expect(outcome.rows_ok).to eq(6)
      expect(outcome.rows_failed).to eq(0)
      expect(messages(outcome, "error")).to be_empty
    end

    it "returns typed rows" do
      row = import(content).valid_rows.second

      expect(row).to eq(product_code: "P-1", product_name: "Water 0.5l", period: Date.new(2024, 2, 1),
                        value: 110.5, group_code: "BEV")
    end

    it "summarises each series with its length category" do
      series = import(content).series

      expect(series.map { |s| s["code"] }).to eq(%w[P-1 P-2])
      expect(series.first).to include("rows" => 3, "first" => "2024-01", "last" => "2024-03", "length" => 3,
                                       "gaps" => 0, "negatives" => 0, "category" => "short", "group_code" => "BEV")
    end
  end

  it "reads a semicolon-separated file with decimal commas (Hungarian Excel)" do
    content = "product_code;product_name;period;value\n" \
              "P-1;Ásványvíz;2024-01;1234,5\n" \
              "P-1;Ásványvíz;2024-02;1 234,75\n" \
              "P-1;Ásványvíz;2024-03;1.234,25\n"

    outcome = import(content)

    expect(outcome).not_to be_fatal
    expect(outcome.separator).to eq(";")
    expect(outcome.valid_rows.map { |r| r[:value] }).to eq([1234.5, 1234.75, 1234.25])
    expect(outcome.valid_rows.first[:product_name]).to eq("Ásványvíz")
  end

  it "uses the separator chosen by the user" do
    content = "product_code;product_name;period;value\nP-1;Water;2024-01;12,5\n"

    outcome = import(content, separator: "semicolon")

    expect(outcome.separator).to eq(";")
    expect(outcome.valid_rows.first[:value]).to eq(12.5)
  end

  it "ignores a UTF-8 byte order mark" do
    content = "\xEF\xBB\xBFproduct_code,product_name,period,value\nP-1,Water,2024-01,10\n".b

    outcome = import(content)

    expect(outcome).not_to be_fatal
    expect(outcome.rows_ok).to eq(1)
  end

  it "rejects a file that is not valid UTF-8" do
    content = "product_code,product_name,period,value\nP-1,Caf\xE9,2024-01,10\n".b

    outcome = import(content)

    expect(outcome).to be_fatal
    expect(outcome.rows_ok).to eq(0)
    expect(messages(outcome).first).to include("not valid UTF-8")
  end

  it "rejects an empty file" do
    expect(messages(import("  \n"))).to eq(["The file is empty."])
  end

  it "rejects a file without the required headers" do
    outcome = import("code,name,period,value\nP-1,Water,2024-01,10\n")

    expect(outcome).to be_fatal
    expect(outcome.valid_rows).to eq([])
    expect(messages(outcome).first).to start_with("Missing column(s): product_code, product_name.")
  end

  it "warns about unknown columns" do
    outcome = import("product_code,product_name,period,value,colour\nP-1,Water,2024-01,10,blue\n")

    expect(outcome).not_to be_fatal
    expect(outcome.issues.first.to_h).to eq("column" => "colour", "severity" => "warning",
                                             "message" => "unknown column(s) are ignored")
  end

  describe "row errors" do
    let(:content) do
      <<~CSV
        product_code,product_name,period,value
        P-1,Water,2024-01,10
        P-1,Water,2024-13,11
        P-1,Water,01/2024,12
        P-1,Water,2024-02,abc
        P-1,Water,2024-01,13
        ,Water,2024-03,14
        P-1,,2024-04,15
        P-1,Water,,16
        P-1,Water,2024-05,
        P-1,Water,2024-06,17
      CSV
    end
    let(:outcome) { import(content) }
    let(:errors) { outcome.issues.select { |issue| issue.severity == "error" } }

    def error_at(row)
      errors.select { |issue| issue.row == row }.map { |issue| [issue.column, issue.message] }
    end

    it "excludes the bad rows and keeps the good ones" do
      expect(outcome).not_to be_fatal
      expect(outcome.rows_total).to eq(10)
      expect(outcome.rows_ok).to eq(2)
      expect(outcome.rows_failed).to eq(8)
      expect(outcome.valid_rows.map { |r| r[:period] }).to eq([Date.new(2024, 1, 1), Date.new(2024, 6, 1)])
    end

    it "reports invalid months" do
      expect(error_at(3)).to eq([["period", "\"2024-13\" is not a valid month; use YYYY-MM (e.g. 2016-11)"]])
      expect(error_at(4).first.first).to eq("period")
    end

    it "reports values that are not numbers" do
      expect(error_at(5)).to eq([["value", "\"abc\" is not a number"]])
    end

    it "reports duplicate months of a product" do
      expect(error_at(6)).to eq([["period", "duplicate: P-1 2024-01 already appears in row 2"]])
    end

    it "reports empty fields" do
      expect(error_at(7)).to eq([["product_code", "is empty"]])
      expect(error_at(8)).to eq([["product_name", "is empty"]])
      expect(error_at(9)).to eq([["period", "is empty"]])
      expect(error_at(10)).to eq([["value", "is empty"]])
    end
  end

  describe "warnings" do
    it "warns about gaps that will be interpolated" do
      outcome = import(series_csv({ code: "P-1", values: [10, 11] }) +
                       "P-1,Product P-1,2022-05,14,\n")

      expect(outcome).not_to be_fatal
      expect(outcome.series.first).to include("length" => 5, "gaps" => 2)
      expect(messages(outcome, "warning"))
        .to include("2 missing month(s) between 2022-01 and 2022-05; they will be filled by linear interpolation")
    end

    it "warns about negative values and keeps them" do
      outcome = import(series_csv({ code: "P-1", values: [10, -3, 12, -1] }))

      expect(outcome.rows_ok).to eq(4)
      expect(outcome.valid_rows.map { |r| r[:value] }).to include(-3.0, -1.0)
      expect(messages(outcome, "warning")).to include("2 negative value(s) (returns or corrections?) are kept as they are")
    end

    it "warns that a 2-month series needs manual planning" do
      outcome = import(series_csv({ code: "P-1", values: [10, 11] }))

      expect(outcome.series.first["category"]).to eq("too_short")
      expect(messages(outcome, "warning").join).to include("only 2 month(s) of data")
    end
  end

  describe "demo tier: one product series per plan" do
    let(:demo_plan) { create(:scenario, user: demo_user) }
    let(:two_products) { series_csv({ code: "P-1", values: [1, 2, 3] }, { code: "P-2", values: [4, 5, 6] }) }

    it "rejects a file with two products" do
      outcome = import(two_products, scenario: demo_plan)

      expect(outcome).to be_fatal
      expect(outcome.rows_ok).to eq(0)
      expect(outcome.valid_rows).to eq([])
      expect(messages(outcome, "error").first)
        .to start_with("The demo version allows 1 product series per plan, but this upload would give the plan 2")
    end

    it "accepts the same file for a full user" do
      expect(import(two_products, scenario: scenario)).not_to be_fatal
    end

    it "counts the plan's existing products in append mode" do
      create(:product, scenario: demo_plan, code: "P-1", values: [1, 2, 3])
      other_product = series_csv({ code: "P-2", values: [4, 5, 6] })

      expect(import(other_product, scenario: demo_plan, mode: "append")).to be_fatal
      expect(import(other_product, scenario: demo_plan, mode: "replace")).not_to be_fatal
      expect(import(series_csv({ code: "P-1", values: [7, 8] }), scenario: demo_plan, mode: "append")).not_to be_fatal
    end

    it "follows the demo_max_products setting" do
      AppSetting.set(:demo_max_products, 2)

      expect(import(two_products, scenario: demo_plan)).not_to be_fatal
    end
  end

  it "counts existing months of a product in append mode" do
    create(:product, scenario: scenario, code: "P-1", values: [1, 2, 3], start: Date.new(2021, 10, 1))

    series = import(series_csv({ code: "P-1", values: [4, 5] }), mode: "append").series.first

    expect(series).to include("rows" => 2, "existing" => 3, "first" => "2021-10", "last" => "2022-02",
                              "length" => 5, "gaps" => 0)
  end
end

RSpec.describe SeriesValidator do
  describe ".parse_number" do
    it "understands decimal points, decimal commas and thousands separators" do
      expect(described_class.parse_number("1234.5")).to eq(1234.5)
      expect(described_class.parse_number("1,234.5")).to eq(1234.5)
      expect(described_class.parse_number("1.234,5")).to eq(1234.5)
      expect(described_class.parse_number("12,5")).to eq(12.5)
      expect(described_class.parse_number("1,234")).to eq(1234.0)
      expect(described_class.parse_number("1,234", decimal_comma: true)).to eq(1.234)
      expect(described_class.parse_number("-7")).to eq(-7.0)
      expect(described_class.parse_number(42)).to eq(42.0)
    end

    it "returns nil for text and blanks" do
      expect(described_class.parse_number("abc")).to be_nil
      expect(described_class.parse_number("12a")).to be_nil
      expect(described_class.parse_number("  ")).to be_nil
    end
  end

  describe ".parse_period" do
    it "parses YYYY-MM into the first day of the month" do
      expect(described_class.parse_period("2024-03")).to eq(Date.new(2024, 3, 1))
      expect(described_class.parse_period(" 2024-3 ")).to eq(Date.new(2024, 3, 1))
    end

    it "rejects other formats and impossible months" do
      expect(described_class.parse_period("2024-13")).to be_nil
      expect(described_class.parse_period("2024-00")).to be_nil
      expect(described_class.parse_period("03/2024")).to be_nil
      expect(described_class.parse_period(nil)).to be_nil
    end
  end

  it "keeps the first product name and warns about a different one" do
    scenario = create(:scenario, user: create(:user, :full))
    rows = [
      { row: 1, product_code: "P-1", product_name: "Water", period: "2024-01", value: "1" },
      { row: 2, product_code: "P-1", product_name: "Still water", period: "2024-02", value: "2" }
    ]

    result = described_class.new(rows, scenario: scenario, user: scenario.user).call

    expect(result.valid_rows.map { |r| r[:product_name] }).to eq(%w[Water Water])
    expect(result.warnings.map(&:message).first).to include("differs from the first name given for P-1")
  end
end
