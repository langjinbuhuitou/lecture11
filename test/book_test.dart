import 'package:flutter_test/flutter_test.dart';
import 'package:lecture11/book.dart';

void main() {
  test('fromJson 和 toJson 保留全部七个字段', () {
    final json = <String, dynamic>{
      'id': 'b01',
      'title': '跨平台之路',
      'category': '计算机技术',
      'author': '张承志',
      'rating': 5,
      'borrowCount': 9,
      'month': '1月',
    };

    final book = Book.fromJson(json);

    expect(book.id, 'b01');
    expect(book.title, '跨平台之路');
    expect(book.category, '计算机技术');
    expect(book.author, '张承志');
    expect(book.rating, 5);
    expect(book.borrowCount, 9);
    expect(book.month, '1月');
    expect(book.toJson(), <String, dynamic>{...json, 'rating': 5.0});
  });

  test('fromJsonSafe 对缺字段、null 和错误类型使用默认值', () {
    final book = Book.fromJsonSafe(const <String, dynamic>{
      'id': 100,
      'title': '只有书名',
      'category': null,
      'author': 200,
      'rating': '5',
      'borrowCount': null,
    });

    expect(book.id, '未提供编号');
    expect(book.title, '只有书名');
    expect(book.category, '未分类');
    expect(book.author, '未知作者');
    expect(book.rating, 0);
    expect(book.borrowCount, 0);
    expect(book.month, '未知月份');
  });

  test('fromJsonSafe 接受合法的 num 类型', () {
    final book = Book.fromJsonSafe(const <String, dynamic>{
      'title': '数值示例',
      'rating': 4.5,
      'borrowCount': 12.0,
    });

    expect(book.rating, 4.5);
    expect(book.borrowCount, 12);
  });
}
