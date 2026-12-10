# API‑LangDetect

A FastAPI service that detects the language of a given text using **two
independent engines** (fastText `lid.176.ftz` + py3langid), merges their
rankings, and returns `{ISO‑639‑1 code: confidence}`.

## Quick start (local)

