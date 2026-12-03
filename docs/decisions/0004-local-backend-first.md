# 0004: Start with a local backend

Date: 2026-12-03. Status: accepted for local development.

## Decision

The owner asked to defer hosting and the other production choices in the
backend handoff, and first build something that can run locally. Begin
with an independent Rust HTTP leaderboard service in `backend/rust`.

Use in-memory boards configured at startup, caller-supplied test player
labels and a loopback-only listener. These are disposable local scaffolding,
not the production storage, identity or anti-cheat model.

## Why

A running service lets us exercise score submission and ranking before
choosing where it will live or how players will sign in. It has no effect
on the games and requires no external accounts or infrastructure.

## Consequences

- This deliberately brings the local service ahead of the handoff's
  proposed game-side stand-in. The optional plugin boundary still applies
  when game integration begins.
- Hosting, durable storage, authentication, privacy/retention, production
  score validation, one service versus one per game, generator packaging
  and cloud-save conflict resolution remain undecided.
- A restart forgets every result. Player labels have no ownership proof.
- No game transmits scores. Consent and offline behavior must be implemented
  and tested before connecting a game to the service.
- This slice adds its contract, Rust tests and CI checks. It claims no
  generated-project or mobile acceptance evidence.
