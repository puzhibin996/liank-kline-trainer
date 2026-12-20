/// 非 Web 平台：不引入浏览器插件，改为复制链接，由用户自行打开。
Future<bool> openLinkImpl(String url) async => false;
