---
name: gortex-
description: "Work in the . area — 3 symbols across 1 files (100% cohesion)"
---

# .

3 symbols | 1 files | 100% cohesion

## When to Use

Use this skill when working on files in:
- `CamelJBang.java`

## Key Files

| File | Symbols |
|------|---------|
| `CamelJBang.java` | CamelJBang, args, main |

## Entry Points

- `CamelJBang.java::CamelJBang.main`

## How to Explore

```
analyze(operation:"communities", id:"community-0")
explore(operation:"context", task:"understand .", format:"gcx")
relations(operation:"usages", target:{symbol:"CamelJBang.java::CamelJBang.main"}, format:"gcx")
```

_`format: "gcx"` returns the [GCX1 compact wire format](../../docs/wire-format.md) — round-trippable, ~27% fewer tokens than JSON. Drop it for JSON output; agents using `@gortex/wire` or the Go `github.com/gortexhq/gcx-go` package decode either._
