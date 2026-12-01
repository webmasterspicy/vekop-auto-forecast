# ERP integration example

These scripts show how an ERP system connects to Auto-Forecast through the API
(`docs/api/swagger.yaml`): push the monthly sales export, start a forecast, and
read the results back.

1. Sign in with a **full** tier account and generate an API token on the
   profile page (the seeded `full@example.com` account already has one).
2. Find the target plan's id with `GET /api/v1/plans`, or let the Ruby script
   create a new plan.

## Ruby (standard library only)

```sh
export AF_URL=http://localhost:3000
export AF_TOKEN=<your token>
ruby push_sales.rb ../../../../data/samples/company_sales_hu.csv      # new plan
ruby push_sales.rb ../../../../data/samples/company_sales_hu.csv 1    # append to plan 1
```

The script reads a CSV export in the upload format (comma or semicolon
separated), posts it to `/api/v1/series`, starts `/api/v1/forecasts`, polls the
run until it finishes and prints the chosen method, accuracy and next month's
plan for each product. A real integration would write those values back into
the ERP's planning tables.

## cURL

```sh
AF_TOKEN=<your token> PLAN_ID=1 ./push_sales.sh
```

Pushes two months of data for one product, starts a forecast and prints the
JSON result.
