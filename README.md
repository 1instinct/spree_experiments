# spree_experiments

A/B experiments and audience targeting for Spree 4.x. Experiments are managed in the Spree admin and read by apps and sites through a small public JSON API.

Status: in development (phase 1).

## What it does

- Create experiments with variants, weights, a surface (`app`, `site`, `both`), and an audience.
- Assign variants to anonymous visitors and keep them stable through signup and across devices.
- Collect exposure and goal events and show results per experiment in the admin.

## Goals

Each experiment has an optional **goal event** (any event name your client sends through `track`) and a **goal window** in days (default 7, max 90). A subject converts when it sends the goal event within the window after its first exposure. Results compare each variant with `control` using a two-sided two-proportion z-test. With no goal event, results count exposed subjects only.

## Install

Add to your Gemfile:

```ruby
gem 'spree_experiments', github: '1instinct/spree_experiments'
```

Then:

```sh
bundle install
bundle exec rails spree_experiments:install:migrations
bundle exec rails db:migrate
```

## API

All requests require the `X-Experiments-Anon-Id` header. Logged-in clients also send their Spree bearer token.

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v2/experiments/assignments` | Variants for the subject. Params: `surface`, `platform`, `app_version`, `locale` |
| POST | `/api/v2/experiments/identify` | Link the anonymous ID to the logged-in user |
| POST | `/api/v2/experiments/events` | Record exposure and goal events (max 100 per request) |

## Client

Use [experiments-js](https://github.com/1instinct/experiments-js) in React Native and Next.js.

## Development

```sh
bundle install
bundle exec rake test_app
bundle exec rspec
```

Design: see `docs/superpowers/specs/2026-12-08-experimentation-design.md` in `dna-admin`.
