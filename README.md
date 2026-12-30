# 课堂作业11：data_app（网络访问、三态列表与本地缓存）

- 课程：移动应用开发
- 学号：20251060075　姓名：林金豪
- 对应实践指南：第11课（第13周）网络访问与异步交互
- 本课作业并入阶段作业三，报告见 [docs/阶段作业三报告-林金豪.docx](docs/阶段作业三报告-林金豪.docx)

## 一、运行方式

```bash
flutter pub get
flutter run -d windows
flutter build windows --release
```

可执行文件：`build/windows/x64/runner/Release/lecture11.exe`。

## 二、数据来源

- 课程统一数据集：`thiswind/flutter-book-demos` 仓库
  - 第一页：`https://raw.githubusercontent.com/thiswind/flutter-book-demos/main/dataset/books_page1.json`
  - 第二页：`https://raw.githubusercontent.com/thiswind/flutter-book-demos/main/dataset/books_page2.json`
  - 空数据：`.../dataset/empty.json`
  - 404 演示：请求仓库里不存在的文件
- 除上述地址外没有访问其他公网接口。数据为教学演示虚构数据，非真实统计，应用“关于”页已标注来源和这句话。

## 三、完成的要求

1. 数据模型
   - `Book.fromJson` 手工解析 `id`、`title`、`category`、`author`、`rating`、`borrowCount`、`month` 七个字段，并提供 `toJson`。
   - `Book.fromJsonSafe` 对缺字段、`null`、类型不对、`num` 情况给默认值，“关于”页有只传 `title` 的兜底演示。
2. 网络请求与异常分类
   - `http.get` + 8 秒 `timeout`；200 解析 JSON，非 200 抛业务异常，`SocketException` / `ClientException` 归为网络异常，`TimeoutException` 归为超时，提示都是中文。
3. 三态列表
   - `_future` 作为 State 成员缓存，只在 `initState`、切换模式、刷新、重试时赋值，`build` 里不发请求，避免请求风暴。
   - `FutureBuilder` 完整处理加载、错误（带重试）、空数据、正常列表四种情况。
   - 顶部三个按钮可切换“正常数据 / 空数据 / 404 异常”。
4. 分页
   - 正常模式先拉第一页 18 条；`RefreshIndicator` 下拉刷新回到第一页；`ScrollController` 接近底部时请求第二页并追加到 36 条，有防重复加载，顶部显示“已加载 x / 共 36 条”。
   - 点击列表进入详情页，展示全部 7 个字段。
5. 本地缓存
   - 只有 HTTP 200 成功才写应用文档目录的 `books_cache.json`。
   - 启动时先读缓存作为 `FutureBuilder` 的 `initialData`，冷启动先显示缓存（并提示“已从本地缓存恢复 N 条”），再进行网络刷新；“关于”页可查看缓存状态、清理缓存。

## 四、目录结构

```
lib/
  main.dart      # 列表、分页、三态、缓存、关于页
  book.dart      # Book 模型（fromJson / fromJsonSafe / toJson）
test/book_test.dart
docs/            # 阶段作业三报告与全部截图
docs/screenshots/
```

## 五、运行截图

第一页 18 条：

![第一页](docs/screenshots/11-01-list-first-page.png)

详情页展示 7 个字段：

![详情](docs/screenshots/11-02-detail-fields.png)

上拉追加第二页，合计 36 条：

![分页](docs/screenshots/11-03-pagination.png)

加载态：

![加载](docs/screenshots/11-04-loading.png)

空数据：

![空态](docs/screenshots/11-05-empty.png)

真实 HTTP 404 与重试：

![错误重试](docs/screenshots/11-06-error-retry.png)

关于页：来源、缓存、兜底演示：

![关于页](docs/screenshots/11-07-about-cache-safe.png)

冷启动先恢复缓存：

![冷启动缓存](docs/screenshots/11-08-cold-cache.png)

## 六、验证结果

- `flutter analyze`：No issues found
- `flutter test`：3 项通过（Book 模型字段、缺字段兜底、JSON 转换）
- 实际网络验证：`books_page1.json` 18 条、`books_page2.json` 18 条、`empty.json` 0 条、不存在文件返回 404
- 手工验证：三态切换、分页到 36 条、详情 7 字段、冷启动缓存恢复、“关于”页缓存 36 条与清理入口

## 七、AI 使用说明

使用 TraeCode AI 辅助编写请求封装、模型解析、分页、缓存和测试。数据来源、虚构数据声明按课程规范标注；README 与报告中的截图均为 Windows 桌面真实运行截图（含任务栏与系统时间）。
