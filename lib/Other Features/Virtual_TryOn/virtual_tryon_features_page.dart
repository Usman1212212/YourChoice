// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'dart:io';
import 'package:clothify/persistent_bottom_nav.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class VirtualTryOnFeaturesPage extends StatefulWidget {
  const VirtualTryOnFeaturesPage({Key? key}) : super(key: key);

  @override
  _VirtualTryOnFeaturesPageState createState() =>
      _VirtualTryOnFeaturesPageState();
}

class _VirtualTryOnFeaturesPageState extends State<VirtualTryOnFeaturesPage>
    with SingleTickerProviderStateMixin {
  File? _userImage;
  File? _designImage;
  String? _originalUserImageName;
  String? _originalDesignImageName;
  bool _isLoading = false;
  String? _resultImageUrl;
  bool _showTips = true;
  late String _serverBaseUrl;
  late AnimationController _animationController;
  final TextEditingController _serverUrlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
    _loadConfig().then((_) {
      // Show URL configuration dialog on first load if not set
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkServerUrl();
        _checkFilePickerAvailability();
      });
    });
  }

  Future<void> _checkServerUrl() async {
    // If using the default URL, prompt user to enter ngrok URL
    if (_serverBaseUrl == 'http://192.168.1.75:3000') {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString('virtual_tryon_server_url');
      if (savedUrl == null ||
          savedUrl.isEmpty ||
          savedUrl == 'http://192.168.1.75:3000') {
        _showServerUrlConfigDialog();
      }
    }
  }

  Future<void> _showServerUrlConfigDialog() async {
    _serverUrlController.text = _serverBaseUrl;
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => AlertDialog(
            title: const Text('Configure Server URL'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Please enter your complete ngrok URL including the endpoint:\n(e.g., https://your-url.ngrok.io/api/virtual-tryon/process)',
                  style: TextStyle(fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Note: Original filenames will be preserved when selecting images - make sure your backend supports the image files you upload.',
                  style: TextStyle(fontSize: 12, color: Colors.blue),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _serverUrlController,
                  decoration: const InputDecoration(
                    hintText: 'https://your-url.ngrok.io/api/virtual-tryon/process',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  keyboardType: TextInputType.url,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  _updateServerUrl(_serverUrlController.text.trim());
                  Navigator.of(context).pop();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF000A3D),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Save'),
              ),
            ],
          ),
    );
  }

  Future<void> _updateServerUrl(String url) async {
    if (url.isEmpty) return;

    // Ensure URL has http/https prefix
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }

    // Remove trailing slash if present
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }

    setState(() {
      _serverBaseUrl = url;
    });

    // Save to shared preferences
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('virtual_tryon_server_url', url);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Server URL updated to: $url'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color.fromARGB(255, 7, 150, 151),
      ),
    );
  }

  Future<void> _loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString('virtual_tryon_server_url');

    setState(() {
      _serverBaseUrl =
          savedUrl ??
          const String.fromEnvironment(
      'SERVER_BASE_URL',
      defaultValue: 'http://192.168.1.75:3000',
    );
    });

    _serverUrlController.text = _serverBaseUrl;
  }

  Future<void> _checkFilePickerAvailability() async {
    try {
      // Try a simple operation to check if file_picker works
      print('Testing FilePicker availability...');
      
      // We don't actually need to pick a file, just check if we can access the platform
      // The isAvailable() method doesn't exist in file_picker 10.1.9
      try {
        // Just access the platform property to check if it's initialized
        final platform = FilePicker.platform;
        print('FilePicker platform instance available: ${platform != null}');
      } catch (e) {
        print('WARNING: FilePicker is not available on this platform!');
        _showErrorMessage('FilePicker is not available on this device. Some features may not work properly.');
      }
    } catch (e) {
      print('Error checking FilePicker availability: $e');
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _serverUrlController.dispose();
    super.dispose();
  }

  bool _isCloudinaryUrl(String url) {
    return url.startsWith('http');
  }

  String _ensureCorrectExtension(String url) {
    if (url.endsWith('.png')) {
      return url.replaceAll('.png', '.jpg');
    } else if (!url.contains('.jpg') && !url.contains('.jpeg')) {
      return '$url.jpg';
    }
    return url;
  }

  // Helper method to ensure file paths are correct across platforms
  Future<String> _getProperFilePath(String filePath) async {
    // On some platforms, we might need to create a copy of the file to ensure access
    if (Platform.isIOS || Platform.isAndroid) {
      // For mobile platforms, we can use the path directly
      return filePath;
    } else {
      // For other platforms, we might need to create a temporary copy
      final tempDir = await getTemporaryDirectory();
      final fileName = path.basename(filePath);
      final targetFile = File('${tempDir.path}/$fileName');
      
      // Copy the file if it doesn't exist
      if (!await targetFile.exists()) {
        await File(filePath).copy(targetFile.path);
      }
      
      return targetFile.path;
    }
  }

  String _getFullUrl(String url) {
    // If it's already a complete URL, return it as is
    if (url.startsWith('http')) {
      return url;
    } 
    
    // Extract just the base domain from the server URL
    String baseUrl = _serverBaseUrl;
    
    try {
      // Parse the URL to get just the scheme and host
      Uri parsedUri = Uri.parse(_serverBaseUrl);
      baseUrl = '${parsedUri.scheme}://${parsedUri.host}';
      if (parsedUri.port != 80 && parsedUri.port != 443) {
        baseUrl += ':${parsedUri.port}';
      }
      
      print('Extracted base URL: $baseUrl');
    } catch (e) {
      print('Error parsing URL: $e');
      // Fall back to a basic extraction
      int endOfScheme = baseUrl.indexOf('://');
      if (endOfScheme != -1) {
        int startOfPath = baseUrl.indexOf('/', endOfScheme + 3);
        if (startOfPath != -1) {
          baseUrl = baseUrl.substring(0, startOfPath);
          print('Fallback base URL extraction: $baseUrl');
        }
      }
    }
    
    return baseUrl + url;
  }

  Future<void> _pickImage(bool isUserImage) async {
    try {
      // Use file_picker to preserve original filenames
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        // Ensure we're not using cached files that might have renamed filenames
        withData: false,
        withReadStream: false,
        // Allow picking from gallery or file system
        allowCompression: false,
      );

      if (result != null && result.files.isNotEmpty) {
        final PlatformFile file = result.files.first;
        
        // Ensure we have a path and name
        if (file.path == null || file.name.isEmpty) {
          throw Exception('Selected file has no path or name');
        }
        
        final String originalFilename = file.name;
        
        print('Selected image filename: $originalFilename');
        print('Selected image path: ${file.path}');
        print('Selected image bytes: ${file.size} bytes');
        
        // Ensure proper file path handling across platforms
        final String properPath = await _getProperFilePath(file.path!);
        
        // Create File object from the path
        final File selectedFile = File(properPath);
        
        // Verify the file exists
        if (!await selectedFile.exists()) {
          throw Exception('Selected file does not exist at path: $properPath');
        }
        
        setState(() {
          if (isUserImage) {
            _userImage = selectedFile;
            _originalUserImageName = originalFilename;
          } else {
            _designImage = selectedFile;
            _originalDesignImageName = originalFilename;
          }
          _resultImageUrl = null;
        });
        
        print('Image selected: ${selectedFile.path}');
        print('Original filename preserved: $originalFilename');
      }
    } catch (e) {
      print('Error picking image: $e');
      _showErrorMessage('Failed to pick image: ${e.toString()}');
    }
  }

  Future<Map<String, dynamic>> _sendTryOnRequest() async {
    // Use the exact URL as entered in the dialog
    final url = Uri.parse(_serverBaseUrl);

    var request = http.MultipartRequest('POST', url);

    // Enhanced logging
    print('===== VIRTUAL TRY-ON REQUEST DETAILS =====');
    print('User image path: ${_userImage!.path}');
    print('User image filename: $_originalUserImageName');
    print('User image size: ${await _userImage!.length()} bytes');
    print('User image extension: ${path.extension(_userImage!.path)}');
    print('Design image path: ${_designImage!.path}');
    print('Design image filename: $_originalDesignImageName');
    print('Design image size: ${await _designImage!.length()} bytes');
    print('Design image extension: ${path.extension(_designImage!.path)}');
    print('Sending request to: $_serverBaseUrl');
    print('==========================================');
    
    // Ensure we have valid filenames
    if (_originalUserImageName == null || _originalUserImageName!.isEmpty) {
      throw Exception('User image filename is missing');
    }
    
    if (_originalDesignImageName == null || _originalDesignImageName!.isEmpty) {
      throw Exception('Design image filename is missing');
    }
    
    // Add the files with preserved original filenames for API compatibility
    final userImageBytes = await _userImage!.readAsBytes();
    final designImageBytes = await _designImage!.readAsBytes();
    
    print('Successfully read ${userImageBytes.length} bytes from user image');
    print('Successfully read ${designImageBytes.length} bytes from design image');
    
    // Add files with explicit original filenames
    request.files.add(
      http.MultipartFile.fromBytes(
        'userImage', 
        userImageBytes,
        filename: _originalUserImageName
      ),
    );
    
    request.files.add(
      http.MultipartFile.fromBytes(
        'designImage', 
        designImageBytes,
        filename: _originalDesignImageName
      ),
    );

    try {
      print('Starting request with original filenames...');
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 90), // Increased timeout for ML processing
      );
      print('Response received with status: ${streamedResponse.statusCode}');
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        print('Error response body: ${response.body}');
        final errorData = json.decode(response.body);
        throw Exception(
          'Server error: ${response.statusCode} - ${errorData['message'] ?? 'Unknown error'}',
        );
      }

      final responseData = json.decode(response.body);
      print('Response data: $responseData');
      return responseData;
    } catch (e) {
      print('Error sending request: $e');
      rethrow;
    }
  }

  Future<void> _processImages() async {
    if (_userImage == null || _designImage == null) {
      _showErrorMessage('Please upload both your picture and design');
      return;
    }

    setState(() {
      _isLoading = true;
      _resultImageUrl = null;
    });

    try {
      print('Starting virtual try-on process...');
      _showProcessingDialog();

      final response = await _sendTryOnRequest();
      print('Request completed, processing response...');

      if (!mounted) return;
      Navigator.of(context).pop();

      if (response['success'] == true && response['resultUrl'] != null) {
        final resultUrl = response['resultUrl'];
        print('Received result URL: $resultUrl');
        setState(() => _resultImageUrl = resultUrl);
        _showResultImage(resultUrl);
      } else {
        print('Invalid response format: $response');
        _showErrorMessage(response['message'] ?? 'Invalid response format');
      }
    } catch (e) {
      print('Error in process images: $e');
      if (mounted) Navigator.of(context).pop();
      _showErrorMessage('Error: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showProcessingDialog() async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _animationController,
                  builder:
                      (_, child) => Transform.rotate(
                        angle: _animationController.value * 2 * 3.14159,
                        child: const SizedBox(
                          width: 60,
                          height: 60,
                          child: CircularProgressIndicator(
                            color: Color(0xFF000A3D),
                            strokeWidth: 4,
                          ),
                        ),
                      ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'AI is processing your images...\nThis may take a moment.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
              ],
            ),
          ),
    );
  }

  void _showErrorMessage(String message) {
    // Add more detailed information if error might be related to filenames
    String displayMessage = message;
    if (message.contains('not found in test dataset') || 
        message.contains('file not found') || 
        message.contains('invalid file')) {
      displayMessage = 'Error: $message\n\nThis may be because the backend requires specific reference image filenames. Check that your backend supports the filenames of the images you\'re uploading.';
    }
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(displayMessage),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red,
        action: SnackBarAction(
          label: 'RETRY',
          textColor: Colors.white,
          onPressed: () {
            if (_userImage != null && _designImage != null) {
              _processImages();
            }
          },
        ),
      ),
    );
  }

  Future<void> _saveAndShareImage(String imageUrl) async {
    try {
      setState(() => _isLoading = true);

      final String fullUrl = _getFullUrl(imageUrl);

      final response = await http.get(Uri.parse(fullUrl));
      if (response.statusCode != 200) {
        throw Exception('Failed to download image');
      }

      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/clothify_tryon_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(response.bodyBytes);

      await Share.shareXFiles([
        XFile(file.path),
      ], text: 'Check out my virtual try-on from Clothify!');
    } catch (e) {
      _showErrorMessage('Error sharing image: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showResultImage(String resultUrl) {
    final fullUrl = _getFullUrl(resultUrl);
    
    // Add debugging for URL construction
    print('RESULT IMAGE URL DETAILS:');
    print('Original result URL from server: $resultUrl');
    print('Constructed full URL: $fullUrl');

    showDialog(
      context: context,
      builder:
          (context) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildResultHeader(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _buildResultImage(fullUrl),
                      const SizedBox(height: 20),
                      _buildResultButtons(resultUrl),
                    ],
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _buildResultHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      decoration: const BoxDecoration(
        color: Color(0xFF000A3D),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Your Virtual Try-On',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildResultImage(String fullUrl) {
    return Stack(
      alignment: Alignment.bottomRight,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Hero(
            tag: 'tryonResult',
            child: Image.network(
              fullUrl,
              height: 350,
              fit: BoxFit.contain,
              cacheWidth: 1200,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return SizedBox(
                  height: 350,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(
                          value:
                              loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                      loadingProgress.expectedTotalBytes!
                                  : null,
                          color: const Color(0xFF000A3D),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Loading image...',
                          style: TextStyle(
                            color: Colors.grey[700],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                return _buildErrorWidget(error);
              },
            ),
          ),
        ),
        _buildWatermark(),
      ],
    );
  }

  Widget _buildErrorWidget(Object error) {
    print('IMAGE LOADING ERROR: $error');
    
    return SizedBox(
      height: 350,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 16),
            const Text(
              'Error loading image',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                error.toString(),
                style: TextStyle(color: Colors.red[300], fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF000A3D),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(context);
                _processImages();
              },
              child: const Text('Try Again'),
            ),
            TextButton(
              onPressed: () {
                // Extract the base domain and construct a direct URL based on actual filenames
                try {
                  Uri parsedUri = Uri.parse(_serverBaseUrl);
                  String baseDomain = '${parsedUri.scheme}://${parsedUri.host}';
                  if (parsedUri.port != 80 && parsedUri.port != 443) {
                    baseDomain += ':${parsedUri.port}';
                  }
                  
                  // Get filename parts for direct URL construction
                  String userFilename = _originalUserImageName ?? "";
                  String designFilename = _originalDesignImageName ?? "";
                  
                  // Use whatever naming pattern is expected by the backend
                  String resultFilename = "${userFilename.split('.')[0]}_${designFilename.split('.')[0]}.png";
                  
                  // Construct direct result URL
                  String directUrl = '$baseDomain/api/virtual-tryon/result/$resultFilename';
                  print('Attempting direct URL: $directUrl');
                  _launchImageInBrowser(directUrl);
                } catch (e) {
                  print('Error constructing direct URL: $e');
                  _showErrorMessage('Could not create direct URL: $e');
                }
              },
              child: const Text('Open in Browser'),
            ),
          ],
        ),
      ),
    );
  }

  void _launchImageInBrowser(String url) async {
    try {
      // This would be better with url_launcher, but for now we'll just show a dialog
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Direct URL'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Copy and open this URL in your browser:'),
                const SizedBox(height: 12),
                SelectableText(url, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      print('Error launching URL: $e');
    }
  }

  Widget _buildWatermark() {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.5),
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Text(
          'Clothify',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildResultButtons(String resultUrl) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildActionButton(
          icon: Icons.check,
          label: 'Done',
          color: const Color.fromARGB(255, 7, 150, 151),
          onPressed: () => Navigator.pop(context),
        ),
        _buildActionButton(
          icon: Icons.share,
          label: 'Share',
          color: Colors.deepPurple,
          onPressed: () => _saveAndShareImage(resultUrl),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
    );
  }

  void _showDebugInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Debug Information'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Server URL: $_serverBaseUrl'),
              const SizedBox(height: 8),
              Text('User Image: ${_userImage?.path ?? 'None'}'),
              Text('User Image Name: $_originalUserImageName'),
              const SizedBox(height: 8),
              Text('Design Image: ${_designImage?.path ?? 'None'}'),
              Text('Design Image Name: $_originalDesignImageName'),
              const SizedBox(height: 8),
              Text('Result URL: $_resultImageUrl'),
              const SizedBox(height: 16),
              const Text('File Picker Version: 10.1.9'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PersistentBottomNav(
      currentIndex: 3,
      child: Scaffold(
        backgroundColor: const Color(0xFF000A3D),
        appBar: AppBar(
          title: const Text('Virtual Try-On'),
          backgroundColor: const Color(0xFFECECEC),
          foregroundColor: Colors.black,
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.help_outline),
              onPressed: () => setState(() => _showTips = !_showTips),
            ),
            IconButton(
              icon: const Icon(Icons.bug_report),
              onPressed: _showDebugInfo,
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: _showServerUrlConfigDialog,
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_showTips) _buildTipsCard(),
              _buildUploadButton(
                label:
                    _userImage != null
                        ? 'Picture Uploaded'
                        : 'Upload Your Picture',
                icon: _userImage != null ? Icons.check_circle : Icons.person,
                color: const Color.fromARGB(255, 7, 150, 151),
                onTap: () => _pickImage(true),
                showSubtitle: _userImage != null,
              ),
              const SizedBox(height: 20),
              _buildUploadButton(
                label:
                    _designImage != null
                        ? 'Design Uploaded'
                        : 'Upload Your Design',
                icon: _designImage != null ? Icons.check_circle : Icons.style,
                color: Colors.deepPurple,
                onTap: () => _pickImage(false),
                showSubtitle: _designImage != null,
              ),
              const SizedBox(height: 30),
              _buildTryOnButton(),
              if (_userImage != null || _designImage != null)
                _buildPreviewSection(),
              if (_resultImageUrl != null) _buildResultSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTipsCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb, color: Colors.amber, size: 24),
              const SizedBox(width: 8),
              const Text(
                'Tips for best results:',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 16),
                onPressed: () => setState(() => _showTips = false),
                constraints: const BoxConstraints.tightFor(
                  width: 20,
                  height: 20,
                ),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '• Use photos with good lighting\n• Choose front-facing poses\n• Select clothing designs with clear outlines',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildUploadButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool showSubtitle = false,
  }) {
    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 50, color: Colors.white),
              const SizedBox(height: 10),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (showSubtitle)
                Text(
                  'Tap to change',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 14,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTryOnButton() {
    return ElevatedButton(
      onPressed: _isLoading ? null : _processImages,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFECECEC),
        foregroundColor: Colors.black,
        minimumSize: const Size(double.infinity, 60),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 4,
      ),
      child:
          _isLoading
              ? const CircularProgressIndicator(color: Color(0xFF000A3D))
              : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.smart_toy, size: 28),
                  SizedBox(width: 10),
                  Text(
                    'AI Try On',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
    );
  }

  Widget _buildPreviewSection() {
    return Container(
      margin: const EdgeInsets.only(top: 30),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Uploaded Files:',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              if (_userImage != null)
                _buildPreviewImage(_userImage!, 'Your Picture'),
              if (_designImage != null)
                _buildPreviewImage(_designImage!, 'Your Design'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewImage(File image, String label) {
    return Column(
      children: [
        Container(
          height: 120,
          width: 120,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white),
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(image, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 5),
        Text(label, style: const TextStyle(color: Colors.white)),
      ],
    );
  }

  Widget _buildResultSection() {
    return Container(
      margin: const EdgeInsets.only(top: 30),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your Latest Result:',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          GestureDetector(
            onTap: () => _showResultImage(_resultImageUrl!),
            child: Container(
              width: double.infinity,
              height: 200,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white),
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Hero(
                  tag: 'tryonResult',
                  child: Image.network(
                    _getFullUrl(_resultImageUrl!),
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Center(
                        child: CircularProgressIndicator(
                          value:
                              loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                      loadingProgress.expectedTotalBytes!
                                  : null,
                          color: const Color(0xFF000A3D),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return Center(
                        child: Icon(
                          Icons.broken_image,
                          color: Colors.white.withOpacity(0.5),
                          size: 48,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              'Tap to view full size',
              style: TextStyle(
                color: Colors.white.withOpacity(0.8),
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildSmallButton(
                icon: Icons.share,
                label: 'Share',
                color: Colors.deepPurple,
                onPressed: () => _saveAndShareImage(_resultImageUrl!),
              ),
              const SizedBox(width: 10),
              _buildSmallButton(
                icon: Icons.refresh,
                label: 'Try Again',
                color: const Color.fromARGB(255, 7, 150, 151),
                onPressed: _processImages,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSmallButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
