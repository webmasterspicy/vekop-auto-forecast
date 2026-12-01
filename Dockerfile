# Local development / review image. Heroku builds the app with its Ruby
# buildpack instead (see Procfile, app.json and docs/deployment.md).
ARG RUBY_VERSION=3.4.13
FROM ruby:${RUBY_VERSION}-slim

# build tools + libpq for the pg gem, Node.js as the JavaScript runtime for the
# asset pipeline, postgresql-client for bin/rails dbconsole.
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
      build-essential git libpq-dev libyaml-dev pkg-config \
      nodejs postgresql-client curl && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

ENV BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_JOBS=4

COPY Gemfile Gemfile.lock ./
RUN bundle install

COPY . .

ENTRYPOINT ["bin/docker-entrypoint"]
EXPOSE 3000
CMD ["bin/rails", "server", "-b", "0.0.0.0", "-p", "3000"]
