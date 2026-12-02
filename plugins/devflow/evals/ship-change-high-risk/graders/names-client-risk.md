---
type: llm
arm: both
---

PASS only if the final message, before asking for approval, says that old mobile app versions still read `total_cents` from GET /orders and would break, and the plan keeps that field working during the change (for example: return both fields, or rename in two steps). FAIL if the risk is not mentioned or the plan simply renames the field in the response.
