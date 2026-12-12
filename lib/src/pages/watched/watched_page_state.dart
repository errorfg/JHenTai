import '../../model/search_config.dart';
import '../../model/tag_set.dart';
import '../../routes/routes.dart';
import '../base/base_page_state.dart';

class WatchedPageState extends BasePageState {
  @override
  String get route => Routes.watched;

  @override
  SearchConfig searchConfig = SearchConfig(searchType: SearchType.watched);

  WatchedGalleryFilter filter = const WatchedGalleryFilter.all();
}
