# api_langdetect/func_langdetect.py
from typing import Dict
import fasttext
from fastapi import HTTPException

def detect_language(text: str) -> Dict:
    """
    Detects the language(s) of the input text and returns a dictionary of
    languages with their probabilities.
    """
    try:
        fasttext_model = fasttext.load_model("./fasttext-models/lid.176.ftz")
        predictions = fasttext_model.predict(text, k=3) # Get top 3 predictions
        languages = predictions[0]
        probabilities = predictions[1]
        result = {lang.replace("__label__", ""): prob for lang, prob in zip(languages, probabilities)}
       
        return result

    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="FastText model not found.  Please ensure lid.176.ftz is in the ./fasttext-models/ directory.")
    except Exception as e:
        print(f"Error during language detection: {type(e).__name__} - {str(e)}")
        raise HTTPException(status_code=500, detail=f"Error during language detection: {str(e)}")