/// 经文模块 UI 文案（中英双语）
///
/// 经文语言切换独立于 App 全局语言（由 BibleModel 管理），
/// 阅读页、目录抽屉、选中操作栏等界面的写死文案统一从这里取，
/// 保证切换经文语言后界面文字一致。
class BibleUiText {
  final String prevChapter;
  final String nextChapter;
  final String firstChapterTip;
  final String lastChapterTip;
  final String copied;
  final String bookmarkAdded;
  final String copy;
  final String addBookmark;
  final String clearSelect;
  final String contents;
  final String tabBook;
  final String tabChapter;
  final String tabVerse;
  final String jumpToVerse;
  final String view;
  final String oldTestament;
  final String newTestament;
  final String noAudioTip;
  final String defaultBookName;

  const BibleUiText({
    required this.prevChapter,
    required this.nextChapter,
    required this.firstChapterTip,
    required this.lastChapterTip,
    required this.copied,
    required this.bookmarkAdded,
    required this.copy,
    required this.addBookmark,
    required this.clearSelect,
    required this.contents,
    required this.tabBook,
    required this.tabChapter,
    required this.tabVerse,
    required this.jumpToVerse,
    required this.view,
    required this.oldTestament,
    required this.newTestament,
    required this.noAudioTip,
    required this.defaultBookName,
  });

  /// 中文文案
  static const zh = BibleUiText(
    prevChapter: '上一章',
    nextChapter: '下一章',
    firstChapterTip: '最前面一节了',
    lastChapterTip: '最后一节了',
    copied: '复制成功',
    bookmarkAdded: '添加成功',
    copy: '复制经文',
    addBookmark: '加入书签',
    clearSelect: '清空选择',
    contents: '目录',
    tabBook: '卷',
    tabChapter: '章',
    tabVerse: '节',
    jumpToVerse: '目录到节',
    view: '视图',
    oldTestament: '旧约',
    newTestament: '新约',
    noAudioTip: '英文版暂无朗读音频',
    defaultBookName: '创世纪',
  );

  /// 英文文案（NIV）
  static const en = BibleUiText(
    prevChapter: 'Previous',
    nextChapter: 'Next',
    firstChapterTip: 'Already at the first chapter',
    lastChapterTip: 'Already at the last chapter',
    copied: 'Copied',
    bookmarkAdded: 'Bookmark added',
    copy: 'Copy',
    addBookmark: 'Bookmark',
    clearSelect: 'Clear',
    contents: 'Contents',
    tabBook: 'Book',
    tabChapter: 'Chapter',
    tabVerse: 'Verse',
    jumpToVerse: 'Jump to verse',
    view: 'View',
    oldTestament: 'Old Testament',
    newTestament: 'New Testament',
    noAudioTip: 'No English audio available',
    defaultBookName: 'Genesis',
  );

  /// 获取指定经文语言对应的界面文案
  /// [lang] 经文语言（zh / en_niv），其他值回退为中文
  static BibleUiText byLang(String lang) => lang == 'en_niv' ? en : zh;
}
