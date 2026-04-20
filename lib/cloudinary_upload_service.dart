import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class CloudinaryUploadService {
  static const String cloudName = 'dehdnjpy0';
  static const String uploadPreset = 'gymate_uploads';

  static Uri get cloudinaryUri =>
      Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/auto/upload');

  static Future<String> uploadFile(
    File file, {
    required String fileName,
    required String folder,
  }) async {
    final request = http.MultipartRequest('POST', cloudinaryUri)
      ..fields['upload_preset'] = uploadPreset
      ..fields['folder'] = folder
      ..files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
          filename: fileName,
        ),
      );

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Cloudinary upload failed: ${response.body}');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final secureUrl = body['secure_url'] as String?;

    if (secureUrl == null || secureUrl.isEmpty) {
      throw Exception('Cloudinary did not return a file URL.');
    }

    return secureUrl;
  }
}
