import os
import subprocess
import time
import json
import requests
import logging
from threading import Thread

# Configure logging
logging.basicConfig(level=logging.INFO, 
                    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# Ngrok auth token
NGROK_AUTH_TOKEN = "2vP3WVIC85GG6HscNlMWwiEuqnq_2R7ALEs2qDTuvaTgqWoNB"

def install_requirements():
    """Install required packages if not already installed."""
    try:
        logger.info("Installing required packages...")
        subprocess.check_call(["pip", "install", "flask", "flask-cors", "pyngrok", "requests"])
        logger.info("Packages installed successfully")
    except subprocess.CalledProcessError as e:
        logger.error(f"Failed to install packages: {str(e)}")
        raise

def setup_ngrok_auth():
    """Set up ngrok authentication."""
    try:
        logger.info("Setting up ngrok authentication...")
        subprocess.check_call(["ngrok", "config", "add-authtoken", NGROK_AUTH_TOKEN])
        logger.info("Ngrok authentication set up successfully")
    except subprocess.CalledProcessError as e:
        logger.error(f"Failed to set up ngrok authentication: {str(e)}")
        logger.info("Will try to set auth token via pyngrok...")

def setup_directories():
    """Set up the required directory structure."""
    try:
        logger.info("Setting up directory structure...")
        directories = [
            './temp_uploads',
            './result'
        ]
        
        for directory in directories:
            os.makedirs(directory, exist_ok=True)
            logger.info(f"Created directory: {directory}")
        
        # Create single_test_pair.txt if it doesn't exist
        single_test_pair_file = './data/single_test_pair.txt'
        if not os.path.exists(single_test_pair_file):
            with open(single_test_pair_file, 'w') as f:
                f.write("")
            logger.info(f"Created file: {single_test_pair_file}")
        
        logger.info("Directory structure set up successfully")
    except Exception as e:
        logger.error(f"Failed to set up directory structure: {str(e)}")
        raise

def start_flask_server():
    """Start the Flask server in a separate process."""
    try:
        logger.info("Starting Flask server...")
        flask_process = subprocess.Popen(["python", "api_server.py"])
        time.sleep(3)  # Give the server time to start
        return flask_process
    except Exception as e:
        logger.error(f"Failed to start Flask server: {str(e)}")
        raise

def start_ngrok(port):
    """Start ngrok and return the public URL."""
    from pyngrok import ngrok, conf

    # Set ngrok auth token
    logger.info("Setting ngrok auth token via pyngrok...")
    conf.get_default().auth_token = NGROK_AUTH_TOKEN

    try:
        logger.info(f"Starting ngrok on port {port}...")
        public_url = ngrok.connect(port).public_url
        logger.info(f"ngrok tunnel established at: {public_url}")
        return public_url
    except Exception as e:
        logger.error(f"Failed to start ngrok: {str(e)}")
        raise

def save_ngrok_url(url):
    """Save the ngrok URL to a file for reference."""
    with open("ngrok_url.txt", "w") as f:
        f.write(url)
    logger.info(f"ngrok URL saved to ngrok_url.txt")

def test_api_connection(url):
    """Test if the API is accessible."""
    try:
        logger.info("Testing API connection...")
        response = requests.get(f"{url}/api/virtual-tryon/result/test")
        if response.status_code == 404:
            logger.info("API is responding (expected 404 for test endpoint)")
            return True
        else:
            logger.warning(f"Unexpected response from API: {response.status_code}")
            return False
    except Exception as e:
        logger.error(f"Failed to connect to API: {str(e)}")
        return False

def print_usage_instructions(url):
    """Print instructions for using the API."""
    print("\n" + "="*80)
    print(f"AIModel Virtual Try-On API Server is running at: {url}")
    print("="*80)
    print("\nAPI Endpoints:")
    print(f"  POST {url}/api/virtual-tryon/process")
    print("      - Upload user image and design image for virtual try-on")
    print("      - Form data parameters: 'userImage' and 'designImage'")
    print("\nFor Flutter app integration:")
    print("  1. Update the SERVER_BASE_URL in your Flutter app to:")
    print(f"     {url}")
    print("  2. The API endpoint URL will be: {url}/api/virtual-tryon/process")
    print("\nPress Ctrl+C to stop the server")
    print("="*80 + "\n")

def main():
    """Main function to run the server with ngrok."""
    try:
        # Install required packages
        install_requirements()
        
        # Set up ngrok authentication
        setup_ngrok_auth()
        
        # Set up directory structure
        setup_directories()
        
        # Start Flask server
        flask_process = start_flask_server()
        
        # Start ngrok
        port = 5000  # Default Flask port
        public_url = start_ngrok(port)
        
        # Save ngrok URL
        save_ngrok_url(public_url)
        
        # Test API connection
        if test_api_connection(public_url):
            print_usage_instructions(public_url)
        
        # Keep the script running
        try:
            while True:
                time.sleep(1)
        except KeyboardInterrupt:
            logger.info("Shutting down...")
            flask_process.terminate()
            logger.info("Server stopped")
    
    except Exception as e:
        logger.error(f"Error: {str(e)}")
        return 1
    
    return 0

if __name__ == "__main__":
    exit(main()) 