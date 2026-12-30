import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 图书模型：严格解析用于网络数据，安全解析用于缓存和兜底演示。
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.category,
    required this.author,
    required this.rating,
    required this.borrowCount,
    required this.month,
  });

  final String id;
  final String title;
  final String category;
  final String author;
  final double rating;
  final int borrowCount;
  final String month;

  /// 手工读取全部七个字段；字段缺失或类型错误时会直接抛出异常。
  factory Book.fromJson(Map<String, dynamic> json) {
    return Book(
      id: json['id'] as String,
      title: json['title'] as String,
      category: json['category'] as String,
      author: json['author'] as String,
      rating: (json['rating'] as num).toDouble(),
      borrowCount: (json['borrowCount'] as num).toInt(),
      month: json['month'] as String,
    );
  }

  /// 对缺字段、null 和错误类型给默认值，保证教学演示不会因此崩溃。
  factory Book.fromJsonSafe(Map<String, dynamic> json) {
    String textOrDefault(String key, String defaultValue) {
      final value = json[key];
      return value is String && value.isNotEmpty ? value : defaultValue;
    }

    final rating = json['rating'];
    final borrowCount = json['borrowCount'];

    return Book(
      id: textOrDefault('id', '未提供编号'),
      title: textOrDefault('title', '未命名图书'),
      category: textOrDefault('category', '未分类'),
      author: textOrDefault('author', '未知作者'),
      rating: rating is num ? rating.toDouble() : 0,
      borrowCount: borrowCount is num ? borrowCount.toInt() : 0,
      month: textOrDefault('month', '未知月份'),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'category': category,
      'author': author,
      'rating': rating,
      'borrowCount': borrowCount,
      'month': month,
    };
  }
}

enum DataMode { normal, empty, notFound }

enum RequestErrorType { business, network, timeout }

/// 将网络、超时和业务错误转换成可直接展示的中文提示。
class BookRequestException implements Exception {
  const BookRequestException(this.message, this.type);

  final String message;
  final RequestErrorType type;

  @override
  String toString() => message;
}

class BookRepository {
  static const String _baseUrl =
      'https://raw.githubusercontent.com/thiswind/flutter-book-demos/main/dataset';
  static const String page1Url = '$_baseUrl/books_page1.json';
  static const String page2Url = '$_baseUrl/books_page2.json';
  static const String emptyUrl = '$_baseUrl/empty.json';
  static const String notFoundUrl = '$_baseUrl/books_not_found.json';

  Future<List<Book>> fetchFirstPage(DataMode mode) {
    switch (mode) {
      case DataMode.normal:
        return _fetch(page1Url);
      case DataMode.empty:
        return _fetch(emptyUrl);
      case DataMode.notFound:
        return _fetch(notFoundUrl);
    }
  }

  Future<List<Book>> fetchSecondPage() => _fetch(page2Url);

  Future<List<Book>> _fetch(String url) async {
    try {
      // 每次请求最多等待 8 秒，避免界面无限处于加载状态。
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        final message = response.statusCode == 404
            ? '服务器找不到请求的数据（404），请切换模式或重试。'
            : '服务器返回 ${response.statusCode}，请求未完成，请重试。';
        throw BookRequestException(message, RequestErrorType.business);
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List<dynamic>) {
        throw const FormatException('顶层数据不是数组');
      }

      return decoded.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('图书条目不是对象');
        }
        return Book.fromJson(item);
      }).toList();
    } on BookRequestException {
      rethrow;
    } on SocketException {
      throw const BookRequestException(
        '网络连接失败，请检查网络连接后重试。',
        RequestErrorType.network,
      );
    } on http.ClientException {
      throw const BookRequestException(
        '网络请求失败，请检查网络连接后重试。',
        RequestErrorType.network,
      );
    } on TimeoutException {
      throw const BookRequestException(
        '请求超过 8 秒，请检查网络后重试。',
        RequestErrorType.timeout,
      );
    } on FormatException {
      throw const BookRequestException(
        '服务器数据格式不正确，请稍后重试。',
        RequestErrorType.business,
      );
    } on TypeError {
      throw const BookRequestException(
        '服务器数据字段不完整，请稍后重试。',
        RequestErrorType.business,
      );
    }
  }
}

/// 使用应用文档目录保存最后一次成功请求的图书数据。
class BookCache {
  static const String fileName = 'books_cache.json';

  Future<File> _cacheFile() async {
    final directory = await getApplicationDocumentsDirectory();
    return File(p.join(directory.path, fileName));
  }

  /// null 表示没有可用缓存；空数组表示曾经成功缓存过空数据。
  Future<List<Book>?> readBooks() async {
    try {
      final file = await _cacheFile();
      if (!await file.exists()) {
        return null;
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List<dynamic>) {
        return null;
      }
      return decoded.map((item) {
        if (item is! Map) {
          return Book.fromJsonSafe(const <String, dynamic>{});
        }
        return Book.fromJsonSafe(Map<String, dynamic>.from(item));
      }).toList();
    } catch (_) {
      // 损坏或无法读取的缓存不应阻止应用启动。
      return null;
    }
  }

  Future<void> writeBooks(List<Book> books) async {
    try {
      final file = await _cacheFile();
      final json = jsonEncode(books.map((book) => book.toJson()).toList());
      await file.writeAsString(json, flush: true);
    } catch (_) {
      // 缓存写入失败不影响已经成功获取的网络数据。
    }
  }

  Future<String> readStatus() async {
    try {
      final file = await _cacheFile();
      final books = await readBooks();
      if (books == null) {
        return '暂无可用缓存\n缓存文件：${file.path}';
      }
      return '已缓存 ${books.length} 条图书\n缓存文件：${file.path}';
    } catch (_) {
      return '缓存状态暂时无法读取。';
    }
  }

  Future<bool> clear() async {
    final file = await _cacheFile();
    if (!await file.exists()) {
      return false;
    }
    await file.delete();
    return true;
  }
}
