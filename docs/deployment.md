# Deployment

The application is built for the architecture described in the grant application
(section 8.2 C): the app server runs on **Heroku**, the central database is on
**AWS** (RDS for PostgreSQL), background work runs on **Redis** with Sidekiq, and there
are two identical environments, **staging** and **production**.

Running the prototype locally needs none of these services: see the README
(`docker compose up`). Heroku and AWS are paid cloud services. The configuration in
this repository is ready for them, but no account is needed to build, run or demo the
app.

```
                    ┌──────────── Heroku pipeline ────────────┐
   browser / ERP ──▶│  staging app            production app  │
                    │  web dyno (Puma)        web dyno (Puma) │
                    │  worker dyno (Sidekiq)  worker dyno     │
                    │  Heroku Redis           Heroku Redis    │
                    └─────────┬───────────────────────┬───────┘
                              │ DATABASE_URL (TLS)    │
                    ┌─────────▼────────┐   ┌──────────▼───────┐
                    │ AWS RDS Postgres │   │ AWS RDS Postgres │
                    │   (staging)      │   │   (production)   │
                    └──────────────────┘   └──────────────────┘
```

## Files

| File | Purpose |
|---|---|
| `Procfile` | `web` (Puma), `worker` (Sidekiq), and `release` (runs migrations before each release goes live) |
| `app.json` | App definition: buildpacks (Node.js for the asset pipeline, Ruby), dyno formation, Heroku Redis add-on, environment variables, review-app setup |
| `package.json` | Pins the Node.js version for the Node.js buildpack. There are no npm dependencies. |
| `config/environments/production.rb` | Production settings: SSL, logging to STDOUT, Redis cache, SMTP |
| `config/environments/staging.rb` | Same as production, with more verbose logging |
| `config/database.yml` | `staging` and `production` read `DATABASE_URL` |
| `config/sidekiq.yml`, `config/initializers/sidekiq.rb` | Queues (`forecasts`, `mailers`, `default`) and the Redis connection from `REDIS_URL` |

## 1. Database: AWS RDS for PostgreSQL

Create one RDS instance per environment, e.g. `vekop-staging` and `vekop-production`:

1. Engine: PostgreSQL 15 or newer. Instance class: `db.t4g.micro` is enough for the prototype.
2. Storage encryption: on. Automated backups: 7 days for production.
3. Network: Heroku dynos have no fixed IP addresses, so the instance is publicly
   reachable and protected by TLS and a strong password. Its security group allows port
   5432. For stricter isolation, use Heroku Private Spaces with VPC peering.
4. Create a database (`vekop`) and an application user that owns it.
5. Require TLS: in the parameter group, set `rds.force_ssl = 1`. Connect with
   `sslmode=require`.

The connection string goes into the app's `DATABASE_URL`:

```
postgres://vekop_app:<password>@vekop-production.xxxxxxxx.eu-central-1.rds.amazonaws.com:5432/vekop?sslmode=require
```

## 2. Heroku apps and pipeline

```sh
heroku pipelines:create vekop-auto-forecast
heroku apps:create vekop-forecast-staging    --region eu
heroku apps:create vekop-forecast-production --region eu
heroku pipelines:add vekop-auto-forecast -a vekop-forecast-staging    -s staging
heroku pipelines:add vekop-auto-forecast -a vekop-forecast-production -s production

for app in vekop-forecast-staging vekop-forecast-production; do
  heroku buildpacks:add -a $app heroku/nodejs
  heroku buildpacks:add -a $app heroku/ruby
  heroku addons:create -a $app heroku-redis:mini
done
```

Connect the pipeline to the GitHub repository and turn on automatic deploys from `main`
to **staging**. After a release has been checked on staging, promote the same build to
production:

```sh
heroku pipelines:promote -a vekop-forecast-staging
```

The `release` phase runs `bin/rails db:migrate` before the new release receives
traffic.

## 3. Environment variables

Set them with `heroku config:set -a <app> KEY=value`. Never commit secrets: the
repository contains no credentials. `config/master.key` is not used.

| Variable | Staging | Production | Notes |
|---|---|---|---|
| `RAILS_ENV` / `RACK_ENV` | `staging` | `production` | |
| `SECRET_KEY_BASE` | generated | generated | `bin/rails secret` |
| `DATABASE_URL` | RDS staging | RDS production | see section 1; `sslmode=require` |
| `REDIS_URL` | set by add-on | set by add-on | Heroku Redis; `rediss://` is supported |
| `APP_HOST` | e.g. `staging.forecast.example.com` | e.g. `forecast.example.com` | host used in e-mail links |
| `MAIL_FROM` | | | sender of all e-mails |
| `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_DOMAIN` | | | any SMTP provider (e.g. an e-mail add-on) |
| `RAILS_MAX_THREADS` | 3 | 3 | Puma threads and database pool |
| `WEB_CONCURRENCY` | 1 | 2 | Puma worker processes per web dyno |
| `SIDEKIQ_CONCURRENCY` | 5 | 5 | parallel forecast jobs per worker dyno |
| `RAILS_LOG_LEVEL` | `debug` | `info` | |

## 4. First deploy

```sh
git push heroku main                     # or deploy from the pipeline
heroku run -a vekop-forecast-staging bin/rails db:seed     # optional demo data (staging only)
heroku ps:scale -a vekop-forecast-production web=1 worker=1
```

Create the first administrator from a console:

```sh
heroku run -a vekop-forecast-production bin/rails console
> u = User.new(email: "admin@your-company.hu", name: "Admin", role: "admin", tier: "full", password: "<strong password>")
> u.skip_confirmation!; u.save!
```

## 5. Operations

- **Health check:** `GET /up` returns 200 when the app boots and reaches the database.
- **Background jobs:** administrators can watch the Sidekiq queues at `/admin/sidekiq`.
- **Logs:** `heroku logs --tail -a <app>`. Forecast run failures are logged with the
  run id and stored on the run (shown on the run page and sent in the e-mail).
- **Scaling:** large uploads mean more forecast jobs. Scale `worker` dynos or raise
  `SIDEKIQ_CONCURRENCY`. The web dynos only serve pages and the API.
- **Backups:** RDS automated backups plus manual snapshots before major releases.
