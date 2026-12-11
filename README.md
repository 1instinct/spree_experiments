# spree_experiments

A/B experiments and audience targeting for Spree 4.x. Experiments are managed in the Spree admin and read by apps and sites through a small public JSON API.

Status: in development (phase 1).

## What it does

- Create experiments with variants, weights, a surface (`app`, `site`, `both`), and an audience.
- Assign variants to anonymous visitors and keep them stable through signup and across devices.
- Collect exposure and goal events and show results per experiment in the admin.

## Goals

Each experiment has an optional **goal event** (any event name your client sends through `track`) and a **goal window** in days (default 7, max 90). A subject converts when it sends the goal event within the window after its first exposure. Results compare each variant with `control` using a two-sided two-proportion z-test. With no goal event, results count exposed subjects only.

## Funnels (optional)

Off by default. Turn the module on in an initializer:

```ruby
SpreeExperiments.funnels_enabled = true
```

With it on, the admin gains Funnels, Items and Layers. Experiments behave the same either way.

- **Layers.** The default stack is Offer, Copy, Content, Landing page, Funnel. It is seed data: rename, reorder, add or remove layers per store.
- **Items.** Reusable pieces of a layer: an offer with a price or booking link, a copy set, a content asset, a page.
- **Funnels.** An ordered list of steps. Each step has a role (`opt_in`, `value`, `ask`, `other`) and links any number of items.

A funnel can only be published once it has, in this order:

| Step | Passes when |
|---|---|
| Opt-in | The step collects an email or a phone number and has consent text |
| Value | A later step links at least one published content item that does not require payment |
| Clear ask | A step after that links exactly one offer, with a price above zero or a link |

The funnel page lists what is missing and keeps Publish disabled until all three pass. Drafts are never blocked. An edit that would break a published funnel is rejected; move it back to draft to rework it. The check is structural: it confirms the steps exist and are wired up, not how good they are.

Not built yet: linking a funnel to an experiment variant, the storefront API for funnels, and re-checking published funnels when one of their items is later unpublished or edited.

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
