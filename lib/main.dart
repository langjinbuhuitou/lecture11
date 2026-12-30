import 'package:flutter/material.dart';

import 'book.dart';

Future<void> main() async {
  // path_provider 需要插件绑定；启动阶段先异步读取缓存，再创建界面。
  WidgetsFlutterBinding.ensureInitialized();
  final cachedBooks = await BookCache().readBooks();
  runApp(MainApp(initialBooks: cachedBooks));
}

class MainApp extends StatelessWidget {
  const MainApp({super.key, this.initialBooks});

  final List<Book>? initialBooks;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '课堂作业 11 data_app',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2457A6)),
        scaffoldBackgroundColor: const Color(0xFFF5F7FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF2457A6),
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
        useMaterial3: true,
      ),
      home: BookHomePage(initialBooks: initialBooks),
    );
  }
}

class BookHomePage extends StatefulWidget {
  const BookHomePage({super.key, this.initialBooks});

  final List<Book>? initialBooks;

  @override
  State<BookHomePage> createState() => _BookHomePageState();
}

class _BookHomePageState extends State<BookHomePage> {
  static const int _totalBooks = 36;

  final BookRepository _repository = BookRepository();
  final BookCache _cache = BookCache();
  final ScrollController _scrollController = ScrollController();

  // Future 只保存在成员中，由 initState、重试和刷新负责替换。
  late Future<List<Book>> _future;
  List<Book> _books = <Book>[];
  DataMode _mode = DataMode.normal;
  int _requestId = 0;
  bool _firstPageReady = false;
  bool _hasMore = false;
  bool _isLoadingMore = false;
  bool _showCacheNotice = false;
  String? _loadMoreError;

  @override
  void initState() {
    super.initState();
    _books = List<Book>.of(widget.initialBooks ?? const <Book>[]);
    _hasMore = _books.length < _totalBooks;
    _showCacheNotice = widget.initialBooks?.isNotEmpty ?? false;
    _scrollController.addListener(_onScroll);

    // 缓存会作为 FutureBuilder 的 initialData，同时这个请求刷新网络数据。
    _future = _loadInitialWithCache();
  }

  Future<List<Book>> _loadInitialWithCache() async {
    final requestId = ++_requestId;
    if (_showCacheNotice) {
      // 冷启动先清晰呈现缓存内容，再进行后台网络刷新，体现“先旧后新”。
      await Future<void>.delayed(const Duration(seconds: 6));
    }
    return _loadFirstPage(_mode, requestId);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  Future<List<Book>> _loadFirstPage(DataMode mode, int requestId) async {
    final books = await _repository.fetchFirstPage(mode);

    // 快速切换模式时，忽略已经过期的请求结果。
    if (requestId != _requestId) {
      return books;
    }

    // 只有 fetchFirstPage 成功返回（HTTP 200）后才会执行到这里。
    await _cache.writeBooks(books);
    if (!mounted || requestId != _requestId) {
      return books;
    }

    setState(() {
      _books = books;
      _firstPageReady = true;
      _hasMore = mode == DataMode.normal;
      _isLoadingMore = false;
      _loadMoreError = null;
      _showCacheNotice = false;
    });
    return books;
  }

  void _startRequest({bool clearBooks = false}) {
    setState(() {
      _showCacheNotice = false;
      _firstPageReady = false;
      _hasMore = false;
      _isLoadingMore = false;
      _loadMoreError = null;
      if (clearBooks) {
        _books = <Book>[];
      }
      _future = _loadFirstPage(_mode, ++_requestId);
    });
  }

  void _changeMode(DataMode mode) {
    if (mode == _mode) {
      return;
    }
    setState(() => _mode = mode);
    _startRequest(clearBooks: true);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _refresh() async {
    // 下拉刷新总是重新请求当前模式的第一页；正常模式即回到 page1。
    _startRequest();
    try {
      await _future;
    } catch (_) {
      // FutureBuilder 已负责展示错误，这里只结束刷新动画。
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients ||
        _mode != DataMode.normal ||
        !_firstPageReady ||
        !_hasMore ||
        _isLoadingMore) {
      return;
    }

    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      _loadNextPage();
    }
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore || !_hasMore || _mode != DataMode.normal) {
      return;
    }

    final requestId = _requestId;
    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });

    try {
      final moreBooks = await _repository.fetchSecondPage();
      if (!mounted || requestId != _requestId || _mode != DataMode.normal) {
        return;
      }

      // _isLoadingMore 在 await 前已置为 true，可避免滚动事件重复请求。
      setState(() {
        _books.addAll(moreBooks);
        _hasMore = false;
        _isLoadingMore = false;
      });
      await _cache.writeBooks(List<Book>.of(_books));
    } catch (error) {
      if (!mounted || requestId != _requestId) {
        return;
      }
      setState(() {
        _isLoadingMore = false;
        _loadMoreError = _errorMessage(error);
      });
    }
  }

  String _errorMessage(Object? error) {
    if (error is BookRequestException) {
      return error.message;
    }
    return '加载失败，请检查网络后重试。';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('课堂作业 11 · data_app'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => const AboutPage(),
                  ),
                );
              },
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.info_outline),
              label: const Text('关于'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              children: <Widget>[
                _buildModeSelector(),
                if (_mode == DataMode.normal) _buildLoadStatus(),
                Expanded(
                  child: FutureBuilder<List<Book>>(
                    future: _future,
                    initialData: widget.initialBooks,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _ErrorView(
                          error: snapshot.error,
                          message: _errorMessage(snapshot.error),
                          onRetry: _startRequest,
                        );
                      }
                      if (_books.isNotEmpty) {
                        return _buildBookList(snapshot);
                      }
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const _LoadingView();
                      }
                      return _EmptyView(onRetry: _startRequest);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeSelector() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Row(
        children: <Widget>[
          _modeButton('正常数据', DataMode.normal),
          const SizedBox(width: 12),
          _modeButton('空数据', DataMode.empty),
          const SizedBox(width: 12),
          _modeButton('404 异常', DataMode.notFound),
        ],
      ),
    );
  }

  Widget _modeButton(String label, DataMode mode) {
    final selected = _mode == mode;
    void onPressed() {
      _changeMode(mode);
    }

    return Expanded(
      child: SizedBox(
        height: 44,
        child: selected
            ? FilledButton(onPressed: onPressed, child: Text(label))
            : OutlinedButton(onPressed: onPressed, child: Text(label)),
      ),
    );
  }

  Widget _buildLoadStatus() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F0FC),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.inventory_2_outlined, size: 20),
          const SizedBox(width: 8),
          Text(
            '已加载 ${_books.length} / 共 $_totalBooks 条',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          const Text('下拉刷新 · 接近底部自动加载'),
        ],
      ),
    );
  }

  Widget _buildBookList(AsyncSnapshot<List<Book>> snapshot) {
    return Column(
      children: <Widget>[
        if (snapshot.connectionState == ConnectionState.waiting)
          if (_showCacheNotice)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4D6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '已从本地缓存恢复 ${_books.length} 条，正在刷新网络数据……',
                style: const TextStyle(fontSize: 15),
              ),
            )
          else
            const LinearProgressIndicator(minHeight: 3),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: _books.length + 1,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == _books.length) {
                  return _buildListFooter();
                }
                final book = _books[index];
                return Card(
                  margin: EdgeInsets.zero,
                  elevation: 1,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    leading: CircleAvatar(child: Text(book.id)),
                    title: Text(
                      book.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        '${book.author} · ${book.category}\n'
                        '${book.month} · 借阅 ${book.borrowCount} 次',
                        style: const TextStyle(fontSize: 15, height: 1.5),
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.star, color: Color(0xFFE29A00)),
                        const SizedBox(width: 4),
                        Text(
                          book.rating.toStringAsFixed(1),
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (context) => BookDetailPage(book: book),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildListFooter() {
    if (_isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('正在加载第 2 页……', style: TextStyle(fontSize: 15)),
          ],
        ),
      );
    }

    if (_loadMoreError != null) {
      return Column(
        children: <Widget>[
          Text(
            _loadMoreError!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFB3261E)),
          ),
          TextButton.icon(
            onPressed: _loadNextPage,
            icon: const Icon(Icons.refresh),
            label: const Text('重试加载下一页'),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Text(
        _hasMore ? '继续下滑，自动加载第 2 页' : '已加载全部 ${_books.length} 条图书',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black54, fontSize: 15),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CircularProgressIndicator(),
          SizedBox(height: 18),
          Text('正在加载图书数据……', style: TextStyle(fontSize: 17)),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.error,
    required this.message,
    required this.onRetry,
  });

  final Object? error;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    var icon = Icons.error_outline;
    if (error is BookRequestException) {
      final type = (error! as BookRequestException).type;
      if (type == RequestErrorType.network) {
        icon = Icons.wifi_off;
      } else if (type == RequestErrorType.timeout) {
        icon = Icons.timer_off_outlined;
      }
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 64, color: const Color(0xFFB3261E)),
            const SizedBox(height: 16),
            const Text(
              '数据加载失败',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.inbox_outlined, size: 64, color: Colors.black45),
          const SizedBox(height: 16),
          const Text(
            '暂无图书数据',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text('empty.json 返回了空列表。', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('重新加载'),
          ),
        ],
      ),
    );
  }
}

class BookDetailPage extends StatelessWidget {
  const BookDetailPage({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(book.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: <Widget>[
              Text(
                book.title,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '图书完整信息（7 个字段）',
                style: TextStyle(fontSize: 16, color: Colors.black54),
              ),
              const SizedBox(height: 20),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: BookFields(book: book),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BookFields extends StatelessWidget {
  const BookFields({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final fields = <MapEntry<String, String>>[
      MapEntry<String, String>('id（编号）', book.id),
      MapEntry<String, String>('title（书名）', book.title),
      MapEntry<String, String>('category（分类）', book.category),
      MapEntry<String, String>('author（作者）', book.author),
      MapEntry<String, String>('rating（评分）', book.rating.toStringAsFixed(1)),
      MapEntry<String, String>('borrowCount（借阅次数）', '${book.borrowCount}'),
      MapEntry<String, String>('month（月份）', book.month),
    ];

    return Column(
      children: <Widget>[
        for (var index = 0; index < fields.length; index++) ...<Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 190,
                  child: Text(
                    fields[index].key,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    fields[index].value,
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
          if (index != fields.length - 1) const Divider(height: 1),
        ],
      ],
    );
  }
}

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  final BookCache _cache = BookCache();
  final Book _safeDemo = Book.fromJsonSafe(const <String, dynamic>{
    'title': '只有书名的图书',
  });
  late Future<String> _cacheStatus;

  @override
  void initState() {
    super.initState();
    _cacheStatus = _cache.readStatus();
  }

  Future<void> _clearCache() async {
    try {
      final deleted = await _cache.clear();
      if (!mounted) {
        return;
      }
      setState(() => _cacheStatus = _cache.readStatus());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(deleted ? '本地缓存已清理。' : '当前没有缓存文件。')),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('缓存清理失败，请稍后重试。')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('关于与本地缓存')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: <Widget>[
              const Text(
                '课堂作业 11：data_app',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              const Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '数据来源',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 10),
                      Text(
                        '课程统一数据集 thiswind/flutter-book-demos',
                        style: TextStyle(fontSize: 17),
                      ),
                      SizedBox(height: 6),
                      Text(
                        '使用 books_page1.json、books_page2.json 和 empty.json。',
                        style: TextStyle(fontSize: 15, color: Colors.black54),
                      ),
                      SizedBox(height: 16),
                      Text(
                        '教学演示虚构数据，非真实统计',
                        style: TextStyle(
                          fontSize: 17,
                          color: Color(0xFFB3261E),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        '本地缓存',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('仅 HTTP 200 成功时写入 books_cache.json。'),
                      const SizedBox(height: 12),
                      FutureBuilder<String>(
                        future: _cacheStatus,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return const Text('缓存状态读取失败。');
                          }
                          if (!snapshot.hasData) {
                            return const Text('正在读取缓存状态……');
                          }
                          return Text(
                            snapshot.data!,
                            style: const TextStyle(fontSize: 15, height: 1.6),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _clearCache,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('清理缓存'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        '缺字段兜底演示',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '输入 Map 只有 title，以下结果由 Book.fromJsonSafe 解析，'
                        '其余字段均显示默认值。',
                        style: TextStyle(fontSize: 15, height: 1.5),
                      ),
                      const SizedBox(height: 12),
                      BookFields(book: _safeDemo),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
