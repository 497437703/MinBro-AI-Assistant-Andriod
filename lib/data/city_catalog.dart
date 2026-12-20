class CatalogCity {
  const CatalogCity(this.labelZh, this.ianaId);

  final String labelZh;
  final String ianaId;
}

/// Shipped IANA city table. Search is offline. 上海 is a pickable city,
/// never the automatic local row.
const kCityCatalog = <CatalogCity>[
  CatalogCity('北京', 'Asia/Shanghai'),
  CatalogCity('上海', 'Asia/Shanghai'),
  CatalogCity('广州', 'Asia/Shanghai'),
  CatalogCity('深圳', 'Asia/Shanghai'),
  CatalogCity('香港', 'Asia/Hong_Kong'),
  CatalogCity('台北', 'Asia/Taipei'),
  CatalogCity('重庆', 'Asia/Shanghai'),
  CatalogCity('成都', 'Asia/Shanghai'),
  CatalogCity('西安', 'Asia/Shanghai'),
  CatalogCity('乌鲁木齐', 'Asia/Urumqi'),
  CatalogCity('东京', 'Asia/Tokyo'),
  CatalogCity('大阪', 'Asia/Tokyo'),
  CatalogCity('首尔', 'Asia/Seoul'),
  CatalogCity('新加坡', 'Asia/Singapore'),
  CatalogCity('曼谷', 'Asia/Bangkok'),
  CatalogCity('河内', 'Asia/Bangkok'),
  CatalogCity('雅加达', 'Asia/Jakarta'),
  CatalogCity('新德里', 'Asia/Kolkata'),
  CatalogCity('迪拜', 'Asia/Dubai'),
  CatalogCity('莫斯科', 'Europe/Moscow'),
  CatalogCity('伊斯坦布尔', 'Europe/Istanbul'),
  CatalogCity('开罗', 'Africa/Cairo'),
  CatalogCity('约翰内斯堡', 'Africa/Johannesburg'),
  CatalogCity('雅典', 'Europe/Athens'),
  CatalogCity('罗马', 'Europe/Rome'),
  CatalogCity('巴黎', 'Europe/Paris'),
  CatalogCity('柏林', 'Europe/Berlin'),
  CatalogCity('阿姆斯特丹', 'Europe/Amsterdam'),
  CatalogCity('伦敦', 'Europe/London'),
  CatalogCity('里斯本', 'Europe/Lisbon'),
  CatalogCity('纽约', 'America/New_York'),
  CatalogCity('华盛顿', 'America/New_York'),
  CatalogCity('芝加哥', 'America/Chicago'),
  CatalogCity('丹佛', 'America/Denver'),
  CatalogCity('洛杉矶', 'America/Los_Angeles'),
  CatalogCity('旧金山', 'America/Los_Angeles'),
  CatalogCity('温哥华', 'America/Vancouver'),
  CatalogCity('墨西哥城', 'America/Mexico_City'),
  CatalogCity('圣保罗', 'America/Sao_Paulo'),
  CatalogCity('布宜诺斯艾利斯', 'America/Argentina/Buenos_Aires'),
  CatalogCity('檀香山', 'Pacific/Honolulu'),
  CatalogCity('安克雷奇', 'America/Anchorage'),
  CatalogCity('悉尼', 'Australia/Sydney'),
  CatalogCity('墨尔本', 'Australia/Melbourne'),
  CatalogCity('奥克兰', 'Pacific/Auckland'),
];

List<CatalogCity> searchCities(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return List.of(kCityCatalog);
  return kCityCatalog.where((c) {
    return c.labelZh.toLowerCase().contains(q) ||
        c.ianaId.toLowerCase().contains(q);
  }).toList();
}
