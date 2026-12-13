# fancy-claude

A personal Claude Code plugin marketplace by Alexander Gavrilov.

## Plugins

| Plugin | Description |
|---|---|
| [fancy-statusline](plugins/fancy-statusline/) | Rich 6-line status bar leading with the session's `@`-addressable name and an auto-derived topic (`FANCY_STATUSLINE_TOPIC=off` to disable), a one-time notice to the session when its context grows (`FANCY_STATUSLINE_CONTEXT_NOTICE=off` to disable), plus model, context, MCP, and rate limit info |

## Add this marketplace

```bash
claude plugin marketplace add alexander-gavrilov/fancy-claude
```

Then install individual plugins:

```bash
claude plugin install fancy-statusline@fancy-claude
```
