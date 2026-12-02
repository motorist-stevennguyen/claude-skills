---
runs: 1
model: sonnet
max_turns: 60
timeout_seconds: 1500
allowed_tools: [Read, Glob, Grep, Skill, Agent, TodoWrite]
---

Ship this with the devflow ship-change workflow: make total() in src/price.js throw a RangeError when any item has a negative qty, with a unit test.
