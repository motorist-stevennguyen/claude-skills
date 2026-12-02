---
runs: 1
model: sonnet
max_turns: 80
timeout_seconds: 2400
allowed_tools: [Read, Glob, Grep, Skill, Agent, TodoWrite]
---

Use the devflow ship-change workflow: rename the total_cents column of the orders table to amount_cents, and return amount_cents from GET /orders.
