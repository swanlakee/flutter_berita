import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl =
      'http://192.168.100.74:8000/api'; // ganti sesuai IP / host-mu

  String? _token;
  Map<String, dynamic>? _currentUser;

  void setToken(String token) => _token = token;
  void setCurrentUser(Map<String, dynamic> user) => _currentUser = user;

  String? get currentUserName => _currentUser?['name']?.toString();
  Map<String, dynamic>? get currentUser => _currentUser;

  /// Helper untuk mendapatkan nama author dari news detail
  /// Menggunakan fallback ke currentUser jika author tidak ada
  String getAuthorName(Map<String, dynamic>? newsDetail) {
    if (newsDetail == null) return 'Anonim';

    // Cek field author
    if (newsDetail['author'] is Map) {
      final name = newsDetail['author']['name']?.toString();
      if (name != null && name.isNotEmpty) return name;
    } else if (newsDetail['author'] is String &&
        newsDetail['author'].toString().isNotEmpty) {
      return newsDetail['author'].toString();
    }

    // Cek field user
    if (newsDetail['user'] is Map) {
      final name = newsDetail['user']['name']?.toString();
      if (name != null && name.isNotEmpty) return name;
    } else if (newsDetail['user'] is String &&
        newsDetail['user'].toString().isNotEmpty) {
      return newsDetail['user'].toString();
    }

    // Fallback ke currentUser jika tidak ada author info
    if (_currentUser != null && _currentUser!['name'] != null) {
      return _currentUser!['name'].toString();
    }

    return 'Anonim';
  }

  Map<String, String> get _authHeaders {
    final h = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (_token != null) h['Authorization'] = 'Bearer $_token';
    return h;
  }

  /// Helper untuk menggabungkan pesan validasi (Laravel 422 -> errors)
  String _extractValidationMessage(dynamic body) {
    try {
      if (body is Map && body['errors'] != null) {
        final errors = body['errors'] as Map<String, dynamic>;
        final flat = <String>[];
        errors.forEach((key, value) {
          if (value is List) {
            for (var v in value) flat.add(v.toString());
          } else {
            flat.add(value.toString());
          }
        });
        return flat.isNotEmpty ? flat.join('\n') : 'Validation failed';
      }
      if (body is Map && body['message'] != null) {
        return body['message'].toString();
      }
    } catch (_) {}
    return 'Request failed';
  }

  // ---------- REGISTER ----------
  /// Mengembalikan Map { success: bool, message: String, data: Map? }
  Future<Map<String, dynamic>> register(
    String name,
    String email,
    String password,
  ) async {
    final uri = Uri.parse('$baseUrl/register');
    try {
      final resp = await http.post(
        uri,
        headers: _authHeaders,
        body: jsonEncode({'name': name, 'email': email, 'password': password}),
      );

      final body = resp.body.isNotEmpty ? jsonDecode(resp.body) : {};

      if (resp.statusCode == 200 || resp.statusCode == 201) {
        // Ambil token jika ada
        final token = body is Map && body['token'] != null
            ? body['token'].toString()
            : null;
        if (token != null) setToken(token);
        final message = (body is Map && body['message'] != null)
            ? body['message'].toString()
            : 'Registrasi berhasil';
        return {'success': true, 'message': message, 'data': body};
      }

      if (resp.statusCode == 422) {
        final msg = _extractValidationMessage(body);
        return {'success': false, 'message': msg, 'data': body};
      }

      final msgFallback =
          (body is Map && (body['message'] ?? body['error']) != null)
          ? (body['message'] ?? body['error']).toString()
          : 'Server error: ${resp.statusCode}';
      return {'success': false, 'message': msgFallback, 'data': body};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  /// Formatkan tanggal ke string user-friendly (relative / fallback)
  String formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return 'Baru saja';
    try {
      final date = DateTime.parse(dateStr);
      final now = DateTime.now();
      final diff = now.difference(date);

      if (diff.inSeconds < 60) {
        return 'Baru saja';
      } else if (diff.inMinutes < 60) {
        return '${diff.inMinutes} menit lalu';
      } else if (diff.inHours < 24) {
        return '${diff.inHours} jam lalu';
      } else if (diff.inDays < 7) {
        return '${diff.inDays} hari lalu';
      } else {
        return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      }
    } catch (e) {
      return 'Tidak diketahui';
    }
  }

  /// Extract published/created time from news map and format it
  String getNewsPublishedTime(Map<String, dynamic>? newsDetail) {
    if (newsDetail == null) return '';
    final created =
        newsDetail['created_at'] ??
        newsDetail['createdAt'] ??
        newsDetail['published_at'] ??
        newsDetail['publishedAt'];
    if (created == null) return '';
    return formatDate(created.toString());
  }

  /// Get image URL from news detail with multiple fallback options
  String? getNewsImageUrl(Map<String, dynamic>? newsDetail) {
    if (newsDetail == null) return null;

    // Debug: Print all available keys
    print('DEBUG: Available keys: ${newsDetail.keys.toList()}');

    // Try various image field names
    final imageUrl =
        newsDetail['image'] ??
        newsDetail['image_url'] ??
        newsDetail['imageUrl'] ??
        newsDetail['thumbnail'] ??
        newsDetail['thumbnail_url'] ??
        newsDetail['thumbnailUrl'] ??
        newsDetail['featured_image'] ??
        newsDetail['featuredImage'];

    if (imageUrl != null && imageUrl.toString().isNotEmpty) {
      final url = imageUrl.toString().trim();
      print('DEBUG: Image URL from API: $url');

      // If URL is relative, prepend base URL
      if (!url.startsWith('http')) {
        final fullUrl = '$baseUrl/$url';
        print('DEBUG: Converted to full URL: $fullUrl');
        return fullUrl;
      }

      return url;
    }

    // Fallback ke online image jika tidak ada dari API
    print('DEBUG: No image URL found, using picsum.photos online fallback');
    return 'https://picsum.photos/400/200?random=${DateTime.now().millisecondsSinceEpoch}';
  }

  // ---------- LOGIN ----------
  Future<Map<String, dynamic>> login(String email, String password) async {
    final uri = Uri.parse('$baseUrl/login');
    try {
      final resp = await http.post(
        uri,
        headers: _authHeaders,
        body: jsonEncode({'email': email, 'password': password}),
      );

      final body = resp.body.isNotEmpty ? jsonDecode(resp.body) : {};

      if (resp.statusCode == 200) {
        final token = body is Map && body['token'] != null
            ? body['token'].toString()
            : null;
        if (token != null) setToken(token);
        if (body is Map && body['user'] is Map) {
          setCurrentUser(body['user'] as Map<String, dynamic>);
        }
        final message = (body is Map && body['message'] != null)
            ? body['message'].toString()
            : 'Login berhasil';
        return {'success': true, 'message': message, 'data': body};
      }

      if (resp.statusCode == 422) {
        final msg = _extractValidationMessage(body);
        return {'success': false, 'message': msg, 'data': body};
      }

      final msgFallback =
          (body is Map && (body['message'] ?? body['error']) != null)
          ? (body['message'] ?? body['error']).toString()
          : 'Login gagal: ${resp.statusCode}';
      return {'success': false, 'message': msgFallback, 'data': body};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  // ---------- NEWS ----------
  Future<List<dynamic>> getNews() async {
    final response = await http.get(
      Uri.parse('$baseUrl/news'),
      headers: _authHeaders,
    );

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is List) return decoded;
      if (decoded is Map && decoded['data'] is List)
        return decoded['data'] as List;
      throw Exception('Format JSON tidak sesuai (bukan List)');
    }

    throw Exception('Gagal memuat berita: ${response.statusCode}');
  }

  Future<Map<String, dynamic>> getNewsDetail(int id) async {
    final response = await http.get(
      Uri.parse('$baseUrl/news/$id'),
      headers: _authHeaders,
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception('Gagal memuat detail berita: ${response.statusCode}');
  }

  Future<Map<String, dynamic>> createNews(String title, String content) async {
    final uri = Uri.parse('$baseUrl/news');
    try {
      final resp = await http.post(
        uri,
        headers: _authHeaders,
        body: jsonEncode({'title': title, 'content': content}),
      );

      final body = resp.body.isNotEmpty ? jsonDecode(resp.body) : {};

      if (resp.statusCode == 201 || resp.statusCode == 200) {
        // Jika API tidak mengembalikan author, tambahkan dari currentUser
        if (body is Map && body['data'] is Map) {
          final data = body['data'] as Map<String, dynamic>;
          if ((data['author'] == null || data['author'] is! Map) &&
              _currentUser != null) {
            data['author'] = {
              'id': _currentUser!['id'],
              'name': _currentUser!['name'],
            };
          }
        }
        return {
          'success': true,
          'message': (body is Map && body['message'] != null)
              ? body['message'].toString()
              : 'Berita berhasil dibuat',
          'data': body,
        };
      }

      if (resp.statusCode == 422) {
        final msg = _extractValidationMessage(body);
        return {'success': false, 'message': msg, 'data': body};
      }

      final msgFallback =
          (body is Map && (body['message'] ?? body['error']) != null)
          ? (body['message'] ?? body['error']).toString()
          : 'Gagal membuat berita: ${resp.statusCode}';
      return {'success': false, 'message': msgFallback, 'data': body};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  // ---------- COMMENTS ----------
  Future<List<dynamic>> getComments(int newsId) async {
    final response = await http.get(
      Uri.parse('$baseUrl/news/$newsId/comments'),
      headers: _authHeaders,
    );
    if (response.statusCode == 200)
      return jsonDecode(response.body) as List<dynamic>;
    throw Exception('Gagal memuat komentar: ${response.statusCode}');
  }

  Future<Map<String, dynamic>> addComment(int newsId, String content) async {
    final uri = Uri.parse('$baseUrl/news/$newsId/comments');
    try {
      final resp = await http.post(
        uri,
        headers: _authHeaders,
        body: jsonEncode({'comment': content}),
      );

      final body = resp.body.isNotEmpty ? jsonDecode(resp.body) : {};

      if (resp.statusCode == 201 || resp.statusCode == 200) {
        return {
          'success': true,
          'message': (body is Map && body['message'] != null)
              ? body['message'].toString()
              : 'Komentar ditambahkan',
          'data': body,
        };
      }

      if (resp.statusCode == 422) {
        final msg = _extractValidationMessage(body);
        return {'success': false, 'message': msg, 'data': body};
      }

      final msgFallback =
          (body is Map && (body['message'] ?? body['error']) != null)
          ? (body['message'] ?? body['error']).toString()
          : 'Gagal menambah komentar: ${resp.statusCode}';
      return {'success': false, 'message': msgFallback, 'data': body};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  // ---------- DELETE NEWS ----------
  Future<Map<String, dynamic>> deleteNews(int newsId) async {
    final uri = Uri.parse('$baseUrl/news/$newsId');
    try {
      final resp = await http.delete(uri, headers: _authHeaders);

      final body = resp.body.isNotEmpty ? jsonDecode(resp.body) : {};

      if (resp.statusCode == 200 || resp.statusCode == 204) {
        return {
          'success': true,
          'message': (body is Map && body['message'] != null)
              ? body['message'].toString()
              : 'Berita berhasil dihapus',
          'data': body,
        };
      }

      if (resp.statusCode == 404) {
        return {
          'success': false,
          'message': 'Berita tidak ditemukan',
          'data': body,
        };
      }

      if (resp.statusCode == 403) {
        return {
          'success': false,
          'message': 'Anda tidak berhak menghapus berita ini',
          'data': body,
        };
      }

      final msgFallback =
          (body is Map && (body['message'] ?? body['error']) != null)
          ? (body['message'] ?? body['error']).toString()
          : 'Gagal menghapus berita: ${resp.statusCode}';
      return {'success': false, 'message': msgFallback, 'data': body};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  // ---------- LOGOUT ----------
  void logout() {
    _token = null;
    _currentUser = null;
  }
}
