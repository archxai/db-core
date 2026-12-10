# db-core/langdetect/config.py
"""
Environment-driven configuration for the langdetect service.

Every value is read once at import time via os.getenv (ArchXAI standard #7).
"""
import os

# ---------------------------------------------------------------------------
# Engines
# ---------------------------------------------------------------------------

# FastText compressed language-ID model (lid.176.ftz)
FASTTEXT_MODEL_PATH = os.getenv("FASTTEXT_MODEL_PATH", "./fasttext-models/lid.176.ftz")

# Number of candidates to request from each engine before ranking
FASTTEXT_TOP_K = int(os.getenv("FASTTEXT_TOP_K", "5"))
LANGID_TOP_K = int(os.getenv("LANGID_TOP_K", "5"))

# py3langid model set ("nb" = full 176-language set shipped with the package)
LANGID_MODEL_SET = os.getenv("LANGID_MODEL_SET", "nb")

# ---------------------------------------------------------------------------
# Response shaping
# ---------------------------------------------------------------------------

# How many top languages PER ENGINE are included in the response.
# The combined ranking is also limited to TOP_N_RESULTS.
TOP_N_RESULTS = int(os.getenv("TOP_N_RESULTS", "2"))

# ---------------------------------------------------------------------------
# Input handling
# ---------------------------------------------------------------------------

# Maximum accepted text length (characters). Longer input is truncated.
MAX_TEXT_LENGTH = int(os.getenv("MAX_TEXT_LENGTH", "100000"))

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------

LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO")
