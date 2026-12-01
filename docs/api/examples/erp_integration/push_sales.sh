#!/bin/sh
# Minimal cURL version of the ERP integration:
#   AF_URL=http://localhost:3000 AF_TOKEN=... PLAN_ID=1 ./push_sales.sh
set -e
AF_URL="${AF_URL:-http://localhost:3000}"
: "${AF_TOKEN:?Set AF_TOKEN to your API token (profile page)}"
: "${PLAN_ID:?Set PLAN_ID to the target plan id (GET /api/v1/plans)}"

# 1. Push two months of sales for one product
curl -sS -X POST "$AF_URL/api/v1/series" \
  -H "Authorization: Token token=$AF_TOKEN" -H "Content-Type: application/json" \
  -d "{\"plan_id\": $PLAN_ID, \"mode\": \"append\", \"data\": [
        {\"product_code\": \"P-100\", \"product_name\": \"Mineral water 1.5l\", \"period\": \"2026-12\", \"value\": 17120, \"group_code\": \"BEV\"},
        {\"product_code\": \"P-100\", \"product_name\": \"Mineral water 1.5l\", \"period\": \"2027-01\", \"value\": 15880, \"group_code\": \"BEV\"}]}"
echo

# 2. Start a 12-month forecast
RUN=$(curl -sS -X POST "$AF_URL/api/v1/forecasts" \
  -H "Authorization: Token token=$AF_TOKEN" -H "Content-Type: application/json" \
  -d "{\"plan_id\": $PLAN_ID, \"horizon\": 12}")
echo "$RUN"
RUN_ID=$(echo "$RUN" | sed -n 's/.*"id":\([0-9]*\).*/\1/p')

# 3. Wait and fetch the results
sleep 3
curl -sS "$AF_URL/api/v1/forecasts/$RUN_ID" -H "Authorization: Token token=$AF_TOKEN"
echo
