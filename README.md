# Clothify

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

# Clothify Skin Tone Analyzer

This feature allows users to upload their photo and receive personalized clothing color recommendations based on their skin tone.

## Features

- Upload a photo of your face
- AI-powered skin tone analysis
- Get personalized color recommendations
- Simple and intuitive UI

## Setup Instructions

### Backend Setup

1. Install Python dependencies:
```bash
pip install flask numpy opencv-python flask-cors
```

2. Run the Flask server:
```bash
python skin_tone_server.py
```

The server will run on `http://localhost:5000` by default.

### Mobile App Configuration

1. Open the Clothify app
2. Navigate to "Other Features" > "Skin Tone Analyzer"
3. Tap the settings icon in the top right corner
4. Enter your server URL (e.g., `http://localhost:5000` for local testing or your ngrok URL for remote access)
5. Save the configuration

## Using the Feature

1. Tap on "Upload Your Photo" to select a photo
2. Ensure the photo has good lighting and clearly shows your face
3. Tap "Analyze Skin Tone"
4. View your skin tone classification and color recommendations

## API Endpoints

### GET /
Returns the API status and available endpoints.

### POST /analyze-skin-tone
Analyzes an uploaded image and returns skin tone information.

**Request:**
- Form data with an 'image' field containing the image file

**Response:**
```json
{
  "success": true,
  "skin_tone": "medium",
  "rgb_values": [153, 124, 112],
  "recommended_colors": ["Olive Green", "Mustard", "Burgundy", "Warm Brown"]
}
```

## Troubleshooting

- If you encounter connection issues, ensure your server is running and the URL is correctly configured in the app
- For local testing on a physical device, use ngrok to expose your local server to the internet
- Ensure good lighting in your photos for accurate skin tone analysis
