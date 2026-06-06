import 'open_url_in_new_tab_stub.dart'
    if (dart.library.html) 'open_url_in_new_tab_web.dart' as impl;

void openUrlInNewTab(String url) {
  impl.openUrlInNewTab(url);
}
