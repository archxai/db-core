"""
Image Enhancement Functions
===========================
Provides preprocessing and enhancement methods for HTR/OCR processing.
"""
import base64
import io
import logging
import os
from typing import Tuple, List

import cv2
import numpy as np
from PIL import Image

logger = logging.getLogger(__name__)


def enhance_line_image(image_np: np.ndarray, method: str = "default") -> np.ndarray:
    """
    Apply image enhancement for better OCR recognition (post-inference).
    """
    if method == "default":
        return image_np

    gray = cv2.cvtColor(image_np, cv2.COLOR_RGB2GRAY)

    if method == "contrast":
        clahe = cv2.createCLAHE(clipLimit=3.0, tileGridSize=(8, 8))
        enhanced = clahe.apply(gray)
        return cv2.cvtColor(enhanced, cv2.COLOR_GRAY2RGB)

    elif method == "binary":
        binary = cv2.adaptiveThreshold(
            gray, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
            cv2.THRESH_BINARY, 21, 10
        )
        return cv2.cvtColor(binary, cv2.COLOR_GRAY2RGB)

    elif method == "sharpen":
        blurred = cv2.GaussianBlur(gray, (0, 0), 3)
        sharpened = cv2.addWeighted(gray, 1.5, blurred, -0.5, 0)
        return cv2.cvtColor(sharpened, cv2.COLOR_GRAY2RGB)

    elif method == "denoise":
        denoised = cv2.fastNlMeansDenoising(gray, None, 10, 7, 21)
        return cv2.cvtColor(denoised, cv2.COLOR_GRAY2RGB)

    elif method == "upscale":
        h, w = gray.shape
        upscaled = cv2.resize(gray, (w * 2, h * 2), interpolation=cv2.INTER_CUBIC)
        return cv2.cvtColor(upscaled, cv2.COLOR_GRAY2RGB)

    return image_np


def _light_denoise(gray: np.ndarray, strength: float = 2.0) -> np.ndarray:
    """
    Light denoising using non-local means.
    
    Preserves text edges while reducing noise and bleed-through.
    Low strength ensures original image characteristics are maintained.
    
    Args:
        gray: Grayscale image
        strength: Denoising strength (1.0-5.0, lower = more preservation)
    
    Returns:
        Lightly denoised grayscale image
    """
    h_param = float(os.getenv("DENOISE_STRENGTH", str(strength)))
    h_param = max(1.0, min(10.0, h_param))
    
    denoised = cv2.fastNlMeansDenoising(
        gray,
        None,
        h=h_param,
        templateWindowSize=5,
        searchWindowSize=11
    )
    
    return denoised


def preprocess_adaptive_threshold(image_np: np.ndarray, method: str = "denoise") -> np.ndarray:
    """
    Preprocess image for historical manuscripts using LIGHT DENOISING ONLY.
    
    NO CLAHE - CLAHE tends to over-amplify bleed-through and wash out text.
    
    Methods:
    - denoise: Light non-local means denoising (recommended)
    - denoise_strong: Stronger denoising for very noisy documents
    - stretch: Mild histogram stretch (preserves contrast, just normalizes range)
    - none: Return original grayscale (no preprocessing)
    """
    # Convert to grayscale
    gray = cv2.cvtColor(image_np, cv2.COLOR_RGB2GRAY)
    
    # Get parameter from environment
    denoise_strength = float(os.getenv("DENOISE_STRENGTH", "2.0"))
    
    if method == "denoise":
        # Light denoising - removes noise/bleed-through while preserving text
        denoised = _light_denoise(gray, strength=denoise_strength)
        return cv2.cvtColor(denoised, cv2.COLOR_GRAY2RGB)
    
    elif method == "denoise_strong":
        # Stronger denoising for very degraded documents
        denoised = _light_denoise(gray, strength=denoise_strength * 2.0)
        return cv2.cvtColor(denoised, cv2.COLOR_GRAY2RGB)
    
    elif method == "stretch":
        # Mild histogram stretching - just normalize the range
        # Does NOT amplify contrast like CLAHE
        in_min = np.percentile(gray, 1)
        in_max = np.percentile(gray, 99)
        
        if in_max > in_min:
            stretched = np.clip((gray - in_min) * 255.0 / (in_max - in_min), 0, 255)
        else:
            stretched = gray
        
        # Apply very light denoising after stretch
        stretched = _light_denoise(stretched.astype(np.uint8), strength=denoise_strength * 0.5)
        return cv2.cvtColor(stretched, cv2.COLOR_GRAY2RGB)
    
    elif method == "none":
        # No preprocessing - return grayscale
        return cv2.cvtColor(gray, cv2.COLOR_GRAY2RGB)
    
    else:
        # Default: light denoising
        denoised = _light_denoise(gray, strength=denoise_strength)
        return cv2.cvtColor(denoised, cv2.COLOR_GRAY2RGB)


def decode_base64_image(base64_str: str) -> Tuple[np.ndarray, int]:
    """Decode base64 string to numpy image array."""
    image_bytes = base64.b64decode(base64_str)
    original_size = len(image_bytes)
    
    image = Image.open(io.BytesIO(image_bytes))
    image_np = np.array(image.convert("RGB"))
    
    return image_np, original_size


def encode_image_to_base64(image_np: np.ndarray) -> Tuple[str, int]:
    """Encode numpy image array to base64 string."""
    pil_image = Image.fromarray(image_np)
    buffer = io.BytesIO()
    pil_image.save(buffer, format="PNG")
    image_bytes = buffer.getvalue()
    
    return base64.b64encode(image_bytes).decode("utf-8"), len(image_bytes)


def process_enhancement(
    base64_str: str, 
    method: str = "contrast",
    return_base64: bool = True
) -> Tuple[str, int, int, str]:
    """Process a single image enhancement (post-inference)."""
    try:
        image_np, original_size = decode_base64_image(base64_str)
        enhanced_np = enhance_line_image(image_np, method)
        
        if return_base64:
            enhanced_base64, enhanced_size = encode_image_to_base64(enhanced_np)
        else:
            enhanced_base64 = ""
            buffer = io.BytesIO()
            Image.fromarray(enhanced_np).save(buffer, format="PNG")
            enhanced_size = len(buffer.getvalue())
        
        return enhanced_base64, enhanced_size, original_size, method
        
    except Exception as e:
        raise ValueError(f"Failed to process image: {str(e)}")


def process_preprocessing(
    base64_str: str,
    method: str = "denoise",
    return_base64: bool = True
) -> Tuple[str, int, int, str]:
    """Process image preprocessing (pre-inference) using light denoising."""
    try:
        image_np, original_size = decode_base64_image(base64_str)
        preprocessed_np = preprocess_adaptive_threshold(image_np, method)
        
        if return_base64:
            preprocessed_base64, preprocessed_size = encode_image_to_base64(preprocessed_np)
        else:
            preprocessed_base64 = ""
            buffer = io.BytesIO()
            Image.fromarray(preprocessed_np).save(buffer, format="PNG")
            preprocessed_size = len(buffer.getvalue())
        
        return preprocessed_base64, preprocessed_size, original_size, method
        
    except Exception as e:
        raise ValueError(f"Failed to preprocess image: {str(e)}")