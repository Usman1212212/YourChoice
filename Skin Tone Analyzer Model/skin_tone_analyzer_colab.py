#!/usr/bin/env python3
"""
Skin Tone Analyzer - All-in-One Colab Script
-------------------------------------------
This single script sets up and runs the skin tone analyzer server on Google Colab.
Just run this entire file in a Colab cell, and it will:
1. Install all dependencies
2. Set up ngrok tunnel
3. Start the Flask server
4. Display the URL to use in the Clothify app
"""

# Cell 1: Install dependencies
import sys
import os
import subprocess
print("Installing dependencies...")
subprocess.check_call([sys.executable, "-m", "pip", "install", 
                      "flask", "flask-cors", "numpy", "opencv-python", 
                      "pyngrok", "pillow", "requests", "scikit-learn"])

# Cell 2: Import libraries
import numpy as np
import cv2
import logging
import tempfile
import json
import threading
import time
from flask import Flask, request, jsonify, send_from_directory
from flask_cors import CORS
from pyngrok import ngrok, conf
import io
from PIL import Image

# Cell 3: Setup logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s',
    handlers=[logging.StreamHandler(sys.stdout)]
)
logger = logging.getLogger("skin_tone_analyzer")

# Cell 4: Create Flask app
app = Flask(__name__)
CORS(app)  # Enable CORS for all routes

# Cell 5: Create uploads directory
UPLOAD_FOLDER = 'uploads'
os.makedirs(UPLOAD_FOLDER, exist_ok=True)
app.config['UPLOAD_FOLDER'] = UPLOAD_FOLDER

# Cell 6: Define color recommendations
color_recommendation = {
    'light': ['Navy', 'Dark Green', 'Deep Red', 'White', 'Black'],
    'medium': ['Olive Green', 'Mustard', 'Burgundy', 'Warm Brown'],
    'dark': ['Blue', 'Pastel', 'Light Gray', 'White']
}

# Cell 7: Define functions for skin tone analysis
def extract_skin_features(image):
    """Extract skin color features from an image"""
    try:
        # Convert to RGB if needed
        if len(image.shape) == 3 and image.shape[2] == 3:
            image_rgb = cv2.cvtColor(image, cv2.COLOR_BGR2RGB)
        else:
            image_rgb = image
            
        image_resized = cv2.resize(image_rgb, (100, 100))
        pixels = image_resized.reshape(-1, 3)
        
        # Filter out very bright and dark pixels
        pixels = pixels[(pixels[:, 0] < 245) & (pixels[:, 1] < 245) & (pixels[:, 2] < 245)]
        
        if len(pixels) == 0:
            logger.warning("No valid pixels found in image, using fallback")
            return np.array([128, 128, 128])  # fallback features
        
        avg_rgb = np.mean(pixels, axis=0)
        return avg_rgb
    except Exception as e:
        logger.error(f"Error extracting skin features: {str(e)}")
        return np.array([128, 128, 128])  # fallback features

def classify_skin_tone(rgb_color):
    """Classify skin tone based on brightness"""
    try:
        r, g, b = rgb_color
        brightness = (r + g + b) / 3
        if brightness > 180:
            return 'light'
        elif brightness > 100:
            return 'medium'
        else:
            return 'dark'
    except Exception as e:
        logger.error(f"Error classifying skin tone: {str(e)}")
        return 'medium'  # fallback classification

# Cell 8: Define Flask routes
@app.route('/')
def index():
    """Root endpoint for testing"""
    return jsonify({
        'status': 'online',
        'message': 'Skin Tone Analyzer API is running',
        'endpoints': ['/analyze-skin-tone', '/health']
    })

@app.route('/health')
def health():
    """Health check endpoint"""
    return jsonify({
        'status': 'healthy',
        'version': '1.0.0'
    })

@app.route('/uploads/<filename>')
def uploaded_file(filename):
    """Serve uploaded files"""
    return send_from_directory(app.config['UPLOAD_FOLDER'], filename)

@app.route('/analyze-skin-tone', methods=['POST'])
def analyze_skin_tone():
    """Analyze skin tone from uploaded image"""
    try:
        if 'image' not in request.files:
            logger.warning("No image file in request")
            return jsonify({'error': 'No image uploaded'}), 400
        
        file = request.files['image']
        if file.filename == '':
            logger.warning("Empty filename in request")
            return jsonify({'error': 'No selected file'}), 400
        
        # Save the file
        filename = os.path.join(app.config['UPLOAD_FOLDER'], file.filename)
        file.save(filename)
        logger.info(f"Saved uploaded file: {filename}")
        
        # Read image file
        img = cv2.imread(filename)
        
        if img is None:
            logger.error(f"Failed to read image: {filename}")
            return jsonify({'error': 'Invalid image format'}), 400
        
        # Extract skin features
        skin_features = extract_skin_features(img)
        
        # Classify skin tone
        tone = classify_skin_tone(skin_features)
        logger.info(f"Classified skin tone: {tone}")
        
        # Get color recommendations
        recommended_colors = color_recommendation.get(tone, [])
        
        # Return results
        return jsonify({
            'success': True,
            'skin_tone': tone,
            'rgb_values': skin_features.tolist(),
            'recommended_colors': recommended_colors,
            'image_url': f"/uploads/{os.path.basename(filename)}"
        })
    except Exception as e:
        logger.error(f"Error processing image: {str(e)}")
        return jsonify({'error': f'Server error: {str(e)}'}), 500

# Cell 9: Function to start the server
def configure_ngrok(auth_token=None):
    """Configure ngrok with an auth token if provided"""
    if auth_token:
        print(f"Configuring ngrok with provided auth token...")
        ngrok.set_auth_token(auth_token)
        return True
    else:
        print("No ngrok auth token provided. Using free tier with limitations:")
        print("- URL will change each time you run this script")
        print("- Limited connections and bandwidth")
        print("- Connection may expire after some time")
        return False

def start_server(auth_token=None):
    """Start the Flask server"""
    try:
        # Configure ngrok if auth token is provided
        configured = configure_ngrok(auth_token)
        
        # Start ngrok tunnel
        public_url = ngrok.connect(5000).public_url
        print("\n" + "=" * 60)
        print(f"Skin Tone Analyzer is now accessible at: {public_url}")
        print("=" * 60)
        print("\nUse this URL in the Clothify app's settings.")
        print("Keep this Colab notebook running while using the app.")
        
        if not configured:
            print("\nTo get more reliable connections:")
            print("1. Sign up for a free ngrok account at https://ngrok.com/")
            print("2. Get your auth token from https://dashboard.ngrok.com/get-started/your-authtoken")
            print("3. Restart this script and provide your auth token when prompted")
        
        # Run the Flask app
        app.run(host='0.0.0.0', port=5000)
    except Exception as e:
        print(f"Error starting server: {str(e)}")

# Cell 10: Main execution
if __name__ == "__main__":
    # Check if running in Colab
    try:
        import google.colab
        IN_COLAB = True
    except:
        IN_COLAB = False
    
    if IN_COLAB:
        print("Running in Google Colab environment")
        
        # Display instructions
        print("\n" + "=" * 60)
        print("SKIN TONE ANALYZER SERVER SETUP")
        print("=" * 60)
        print("\nThis script will:")
        print("1. Install all required dependencies")
        print("2. Set up ngrok tunnel for remote access")
        print("3. Start the Flask server")
        print("4. Display the URL to use in the Clothify app")
        print("\nIMPORTANT: Keep this notebook running while using the app!")
        print("=" * 60 + "\n")
        
        # Use hardcoded auth token - REPLACE THIS WITH YOUR ACTUAL TOKEN
        auth_token = "2xatYV55YjmL2TjozHdOnNmhqsB_2pXeP9EHzDvThcA5X2qcB"  # Replace with your actual ngrok auth token
        
        # Start the server
        start_server(auth_token)
    else:
        print("This script is designed to run in Google Colab.")
        print("Please open this file in Google Colab and run it there.")
        
# To use this script in Google Colab:
# 1. Create a new Colab notebook
# 2. Copy this entire script into a cell
# 3. Run the cell
# 4. Enter your ngrok auth token when prompted (optional)
# 5. Copy the displayed ngrok URL
# 6. Use that URL in the Clothify app settings 