import os
import shutil
import subprocess
import time
from flask import Flask, request, jsonify, send_file
from flask_cors import CORS
from werkzeug.utils import secure_filename
import logging
from threading import Thread
import uuid
import json

app = Flask(__name__)
CORS(app)  # Enable CORS for all routes

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Configuration
UPLOAD_FOLDER = './temp_uploads'
RESULT_FOLDER = './result'
DATA_DIR = './data'
TEST_IMAGE_DIR = os.path.join(DATA_DIR, 'test', 'image')
TEST_CLOTH_DIR = os.path.join(DATA_DIR, 'test', 'cloth')
SINGLE_TEST_PAIR_FILE = os.path.join(DATA_DIR, 'single_test_pair.txt')

# Ensure directories exist
os.makedirs(UPLOAD_FOLDER, exist_ok=True)
os.makedirs(RESULT_FOLDER, exist_ok=True)

def is_valid_image(filename):
    """Check if the file is a valid image."""
    allowed_extensions = {'png', 'jpg', 'jpeg'}
    return '.' in filename and filename.rsplit('.', 1)[1].lower() in allowed_extensions

def find_matching_image(image_path, directory):
    """Find if the uploaded image matches any image in the directory."""
    # In a real implementation, you might use image similarity algorithms
    # For now, we'll just check if the filename exists
    filename = os.path.basename(image_path)
    target_path = os.path.join(directory, filename)
    if os.path.exists(target_path):
        return filename
    return None

def update_test_pair_file(person_image, cloth_image):
    """Update the single_test_pair.txt file with the new pair."""
    with open(SINGLE_TEST_PAIR_FILE, 'w') as f:
        f.write(f"{person_image} {cloth_image}")
    logger.info(f"Updated test pair file with: {person_image} {cloth_image}")

def run_virtual_tryon():
    """Run the HR-VITON model."""
    cmd = [
        "python", "test_generator.py",
        "--occlusion",
        "--cuda", "True",
        "--gpu_ids", "0",
        "--test_name", "single_test",
        "--tocg_checkpoint", "./eval_models/weights/v0.1/mtviton.pth",
        "--gen_checkpoint", "./eval_models/weights/v0.1/gen.pth",
        "--datasetting", "unpaired",
        "--dataroot", "./data",
        "--data_list", "single_test_pair.txt",
        "--output_dir", "./result"
    ]
    
    try:
        logger.info("Starting HR-VITON model...")
        process = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        stdout, stderr = process.communicate()
        
        if process.returncode != 0:
            logger.error(f"Error running model: {stderr.decode()}")
            return False
        
        logger.info("Model execution completed successfully")
        return True
    except Exception as e:
        logger.error(f"Exception running model: {str(e)}")
        return False

def get_result_image_path(person_image, cloth_image):
    """Get the path of the result image for the given person and clothing images.
    
    Args:
        person_image: Filename of the person image (e.g., '00013_00.jpg')
        cloth_image: Filename of the clothing image (e.g., '00057_00.jpg')
    
    Returns:
        Path to the result image, or None if not found
    """
    # Remove file extensions to get base names
    person_base = os.path.splitext(person_image)[0]
    cloth_base = os.path.splitext(cloth_image)[0]
    
    # Expected result filename patterns
    # Pattern 1: person_cloth.png (e.g., 00013_00_00057_00.png)
    pattern1 = f"{person_base}_{cloth_base}.png"
    # Pattern 2: person_cloth.jpg (e.g., 00013_00_00057_00.jpg)
    pattern2 = f"{person_base}_{cloth_base}.jpg"
    
    logger.info(f"Looking for result image with patterns: {pattern1} or {pattern2}")
    
    # Check in the result directory
    result_dir = RESULT_FOLDER
    
    if not os.path.exists(result_dir):
        logger.error(f"Result directory not found: {result_dir}")
        return None
    
    # Check for pattern matches
    for filename in os.listdir(result_dir):
        if filename == pattern1 or filename == pattern2:
            logger.info(f"Found result image: {filename}")
            return os.path.join(result_dir, filename)
    
    # If specific pattern not found, fall back to most recent file
    logger.warning(f"Specific result image pattern not found, falling back to most recent image")
    
    files = [os.path.join(result_dir, f) for f in os.listdir(result_dir) 
             if f.endswith('.jpg') or f.endswith('.png')]
    
    if not files:
        logger.error("No result images found")
        return None
    
    # Return the most recent file
    return max(files, key=os.path.getctime)

@app.route('/api/virtual-tryon/process', methods=['POST'])
def process_virtual_tryon():
    """Process virtual try-on request."""
    if 'userImage' not in request.files or 'designImage' not in request.files:
        return jsonify({'success': False, 'message': 'Missing required images'}), 400
    
    user_image = request.files['userImage']
    design_image = request.files['designImage']
    
    if user_image.filename == '' or design_image.filename == '':
        return jsonify({'success': False, 'message': 'No selected files'}), 400
    
    if not is_valid_image(user_image.filename) or not is_valid_image(design_image.filename):
        return jsonify({'success': False, 'message': 'Invalid file format'}), 400
    
    try:
        # Save uploaded files to temp directory
        user_image_path = os.path.join(UPLOAD_FOLDER, secure_filename(user_image.filename))
        design_image_path = os.path.join(UPLOAD_FOLDER, secure_filename(design_image.filename))
        
        user_image.save(user_image_path)
        design_image.save(design_image_path)
        
        logger.info(f"Saved user image to {user_image_path}")
        logger.info(f"Saved design image to {design_image_path}")
        
        # Check if images match existing test images
        person_match = find_matching_image(user_image_path, TEST_IMAGE_DIR)
        cloth_match = find_matching_image(design_image_path, TEST_CLOTH_DIR)
        
        # Return error if images don't match existing test images
        if not person_match:
            return jsonify({'success': False, 'message': 'Person image not found in test dataset'}), 400
        
        if not cloth_match:
            return jsonify({'success': False, 'message': 'Clothing image not found in test dataset'}), 400
        
        # Update the test pair file
        update_test_pair_file(person_match, cloth_match)
        
        # Run the model
        success = run_virtual_tryon()
        if not success:
            return jsonify({'success': False, 'message': 'Error processing images'}), 500
        
        # Wait a moment for the file to be written
        time.sleep(1)
        
        # Get the result image
        result_image_path = get_result_image_path(person_match, cloth_match)
        if not result_image_path:
            return jsonify({'success': False, 'message': 'Result image not found'}), 500
        
        # Get just the filename for the URL
        result_filename = os.path.basename(result_image_path)
        
        # Return the result
        return jsonify({
            'success': True,
            'resultUrl': f"/api/virtual-tryon/result/{result_filename}",
            'message': 'Virtual try-on completed successfully'
        })
    
    except Exception as e:
        logger.error(f"Error processing request: {str(e)}")
        return jsonify({'success': False, 'message': f'Server error: {str(e)}'}), 500

@app.route('/api/virtual-tryon/result/<path:filename>', methods=['GET'])
def get_result(filename):
    """Serve the result image."""
    try:
        # Check if the file exists in the result folder
        file_path = os.path.join(RESULT_FOLDER, filename)
        if os.path.exists(file_path):
            return send_file(file_path)
        
        # If file not found, return an error
        logger.error(f"Result image not found: {filename}")
        return jsonify({'success': False, 'message': 'Result image not found'}), 404
    except Exception as e:
        logger.error(f"Error serving result: {str(e)}")
        return jsonify({'success': False, 'message': f'Error serving result: {str(e)}'}), 404

if __name__ == '__main__':
    # Start the Flask app
    port = int(os.environ.get('PORT', 5000))
    app.run(host='0.0.0.0', port=port) 