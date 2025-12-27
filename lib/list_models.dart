import 'dart:io';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

void main() async {
  // Load .env manually since we are running a script
  final envFile = File('c:/Users/Claud/Desktop/editorVideoAI/.env');
  if (!envFile.existsSync()) {
    print('Error: .env file not found at ${envFile.path}');
    return;
  }
  
  final lines = await envFile.readAsLines();
  String? apiKey;
  for (var line in lines) {
    if (line.startsWith('GEMINI_API_KEY=')) {
      apiKey = line.split('=')[1].trim();
      break;
    }
  }

  if (apiKey == null || apiKey == 'YOUR_API_KEY_HERE') {
    print('Error: Invalid or missing GEMINI_API_KEY in .env');
    return;
  }

  print('Using API Key: ${apiKey.substring(0, 5)}...');

  try {
    final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: apiKey);
    // There isn't a direct "listModels" method exposed in the high-level GenerativeModel class 
    // in the Dart SDK in the same way as curl.
    // However, we can try to test a simple prompt to verify access.
    // To LIST models, we typically need to use the REST API.
    
    print('Dart SDK does not have a direct "listModels" CLI helper easily accessible.');
    print('I will use curl to fetch the list of available models for your key.');
    
  } catch (e) {
    print('Error: $e');
  }
}
