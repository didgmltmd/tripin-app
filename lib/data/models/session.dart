// GET /session 응답 모양(백엔드 api.ts, 웹 lib/types.ts).
import 'json.dart';

class User implements JsonModel {
  const User({required this.id, required this.nickname});

  /// 둘 다 필수.
  factory User.fromJson(Json j) => User(id: reqInt(j, 'id'), nickname: reqString(j, 'nickname'));

  final int id;
  final String nickname;

  @override
  Json toJson() => {'id': id, 'nickname': nickname};
}

/// links 한 줄. username은 모를 수 있다(igName으로 대체 문구).
class Link implements JsonModel {
  const Link({required this.username, required this.linkedAt});

  factory Link.fromJson(Json j) => Link(username: asStringOrNull(j['username']), linkedAt: asInt(j['linkedAt']));

  final String? username;

  /// epoch ms
  final int linkedAt;

  @override
  Json toJson() => {'username': username, 'linkedAt': linkedAt};
}

class SessionFeatures implements JsonModel {
  const SessionFeatures({this.ai = false, this.places = 'osm'});

  factory SessionFeatures.fromJson(Json j) =>
      SessionFeatures(ai: asBool(j['ai']), places: asString(j['places'], 'osm'));

  final bool ai;

  /// 'google' | 'osm'
  final String places;

  @override
  Json toJson() => {'ai': ai, 'places': places};
}

class Session implements JsonModel {
  const Session({
    this.user,
    this.links = const [],
    this.methods = const [],
    this.providers = const {},
    this.account,
    this.features = const SessionFeatures(),
  });

  factory Session.fromJson(Json j) {
    final u = asMapOrNull(j['user']);
    final p = asMap(j['providers']);
    return Session(
      user: u == null ? null : User.fromJson(u),
      links: asModelList(j['links'], Link.fromJson),
      methods: asStringList(j['methods']),
      providers: {for (final e in p.entries) if (e.value is bool) e.key: e.value as bool},
      account: asStringOrNull(j['account']),
      features: SessionFeatures.fromJson(asMap(j['features'])),
    );
  }

  final User? user;
  final List<Link> links;
  final List<String> methods;
  final Map<String, bool> providers;
  final String? account;
  final SessionFeatures features;

  @override
  Json toJson() => {
        'user': user?.toJson(),
        'links': [for (final l in links) l.toJson()],
        'methods': methods,
        'features': features.toJson(),
        'providers': providers,
        'account': account,
      };
}
