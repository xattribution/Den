import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'account.dart';
import 'hlc.dart';

/// Record type names used in [Change.type]. See ARCHITECTURE.md, "Record types and fields".
abstract final class RecordType {
  static const family = 'family';
  static const member = 'member';
  static const device = 'device';
  static const category = 'category';
  static const event = 'event';
  static const eventException = 'eventException';
  static const chore = 'chore';
  static const completion = 'completion';
  static const adjustment = 'adjustment';
  static const goal = 'goal';
  static const reward = 'reward';
  static const redemption = 'redemption';
  static const list = 'list';
  static const item = 'item';
  static const subscription = 'subscription';
  static const connection = 'connection';
  static const photo = 'photo';
  static const signInTries = 'signInTries';
  static const inviteKey = 'inviteKey';
  static const familyLink = 'familyLink';

  static const all = {
    family, member, device, category, event, eventException, chore, completion, adjustment,
    goal, reward, redemption, list, item, subscription, connection, photo, signInTries, inviteKey,
    familyLink,
  };
}

/// The pictogram keys records use for icons. The app maps each to a drawing; other clients may
/// store other names, which draw nothing.
abstract final class PictogramKeys {
  static const chores = [
    'check', 'bed', 'tooth', 'broom', 'trash', 'recycle', 'dishes', 'cooking', 'laundry', 'hanger',
    'bath', 'shower', 'toilet', 'spray', 'pet', 'plant', 'leaf', 'book', 'homework', 'backpack',
    'music', 'shoes', 'car', 'mail', 'tools', 'pill', 'science',
  ];
  static const categories = [
    'calendar', 'school', 'sports', 'work', 'health', 'birthday', 'holiday', 'family', 'travel',
    'music', 'party',
  ];
  static const rewards = ['gift', 'film', 'game', 'pizza', 'moon', 'money', 'ticket', 'treat'];

  /// One per [ListKind], by name.
  static const lists = ['shopping', 'checklist', 'packing', 'meal'];
}

/// Space ids. A record lives in exactly one space; devices receive only the spaces they may read.
abstract final class Space {
  static const family = 'f';
  static const parents = 'p';
  static String member(String memberId) => 'm:$memberId';
  static bool isMember(String space) => space.startsWith('m:');
  static String? memberOf(String space) => isMember(space) ? space.substring(2) : null;
}

/// Who can see an item, as offered in the UI. Maps to a [Space].
enum Audience {
  everyone,
  parents,
  justMe;

  String spaceFor(String memberId) => switch (this) {
        Audience.everyone => Space.family,
        Audience.parents => Space.parents,
        Audience.justMe => Space.member(memberId),
      };

  static Audience ofSpace(String space) => space == Space.family
      ? Audience.everyone
      : space == Space.parents
          ? Audience.parents
          : Audience.justMe;
}

enum Role { parent, adult, kid, guest }

enum Tier { preReader, little, big, teen }

/// A person's color: the family pack, in the order new people get them. The app draws each
/// as a validated hex; color is never the only clue, since every person also has a picture or
/// initial and a name. Records written before the pack carry one of ten older names, which
/// [parse] reads as the nearest color.
enum Marker {
  sky,
  grass,
  lavender,
  tangerine,
  aqua,
  coral,
  sunshine,
  bubblegum;

  /// The names earlier versions wrote, read as the nearest family color. `sky` kept its name.
  static const Map<String, Marker> legacyNames = {
    'blue': sky,
    'green': grass,
    'plum': lavender,
    'orange': tangerine,
    'teal': aqua,
    'pink': bubblegum,
    'brown': coral,
    'olive': sunshine,
    'slate': lavender,
  };

  /// Every name a record may carry: today's eight and the older ones.
  static List<String> get allNames => [for (final m in values) m.name, ...legacyNames.keys];

  /// The color [raw] names, older names included; null for anything else.
  static Marker? parse(Object? raw) {
    if (raw is! String) return null;
    for (final m in values) {
      if (m.name == raw) return m;
    }
    return legacyNames[raw];
  }

  /// The color a new person gets: the first in order nobody has yet or, once all eight are
  /// taken, the one the fewest people share.
  static Marker next(Iterable<Marker> taken) {
    final counts = {for (final m in values) m: 0};
    for (final m in taken) {
      counts[m] = counts[m]! + 1;
    }
    var best = values.first;
    for (final m in values) {
      if (counts[m]! < counts[best]!) best = m;
    }
    return best;
  }
}

/// Which shades of the eight [Marker] colors a family sees (`family.colors`), the same for
/// everyone in it. Each person keeps their color's place, so changing packs changes shades, never
/// who has which color. The app holds each pack's validated hexes; [bright] is the default.
enum ColorPack {
  bright,
  deep,
  soft,
  bold;

  /// The pack [raw] names; [bright] for anything else.
  static ColorPack parse(Object? raw) {
    for (final p in values) {
      if (p.name == raw) return p;
    }
    return bright;
  }
}

/// The animals earlier versions offered as a person's look. Members now have a [Picture]; an
/// older member's animal is read as the matching picture.
enum Animal { cat, dog, rabbit, bird, butterfly, fish, horse, cow, bug }

/// What stands for a person: the id of a picture from the app's pack (`fox`, `dinosaur`),
/// [initial] for the first letter of their name, or `photo:<id>` for a small photo kept as a
/// [Photo] record in the family space.
abstract final class Picture {
  static const initial = 'initial';

  /// What a member's picture starts with when it is a photo: `photo:<photo record id>`.
  static const photoPrefix = 'photo:';

  /// The picture that shows the photo record [photoId].
  static String photo(String photoId) => '$photoPrefix$photoId';

  /// The photo record [picture] shows, or null when it isn't a photo.
  static String? photoIdOf(String picture) =>
      picture.startsWith(photoPrefix) && picture.length > photoPrefix.length ? picture.substring(photoPrefix.length) : null;

  /// The pack's pictures by id, in the order the app shows them (its test checks they match), so
  /// surfaces without the artwork (MCP, the assistant) can offer them by name.
  static const pack = [
    'fox', 'bear', 'cat', 'dog', 'bunny', 'owl', 'panda', 'frog', //
    'whale', 'octopus', 'turtle', 'ladybug', 'bee', 'butterfly', 'snail', 'chick',
    'strawberry', 'avocado', 'pizza', 'cupcake', 'watermelon', 'banana', 'icecream', 'pancakes',
    'sunflower', 'cactus', 'mushroom', 'tree', 'rainbow', 'sun', 'moon', 'cloud',
    'soccer', 'basketball', 'rocket', 'guitar', 'palette', 'kite', 'dinosaur', 'robot',
    'house', 'sailboat', 'balloon', 'teacup', 'tent', 'star', 'crown', 'camera',
    'firefighter', 'police', 'doctor', 'spy', 'ninja', 'armyman', 'astronaut', 'pirate',
    'tank', 'jet', 'racecar', 'firetruck', 'helicopter', 'train', 'sheriff', 'revolver',
  ];

  static final RegExp _key = RegExp(r'^[a-z][a-z0-9:_-]{0,63}$');

  static bool valid(Object? raw) => raw is String && _key.hasMatch(raw);

  /// The picture an older member's animal reads as; the pack has no horse or cow.
  static String forAnimal(Animal animal) => switch (animal) {
        Animal.cat => 'cat',
        Animal.dog => 'dog',
        Animal.rabbit => 'bunny',
        Animal.bird => 'owl',
        Animal.butterfly => 'butterfly',
        Animal.fish => 'whale',
        Animal.bug => 'ladybug',
        Animal.horse || Animal.cow => initial,
      };
}

enum DeviceKind { phone, tablet, desktop, browser, hub, display }

enum DeviceMode { personal, shared, hub }

enum Grant { events, chores, lists, points }

enum ListKind { shopping, checklist, packing, meal }

enum ListLifecycle { running, dated, event }

enum GoalMode { target, race }

enum GoalRepeat { none, weekly, monthly }

enum RedemptionStatus { requested, approved, declined }

enum DisplayLayout { today, week, month, lists, photos }

/// What a capture read: the thing someone photographed, shared, said or typed; or, for
/// [assistant], that the in-app assistant made the change while someone talked to it.
enum CaptureKind { photo, screenshot, pdf, email, message, link, voice, typed, assistant }

/// Where a record added by capture came from, written as `_from` on the change that made it:
/// what was read and, when a model read it, which one ("On this phone", "Claude").
@immutable
class CaptureOrigin {
  const CaptureOrigin(this.kind, {this.reader});

  final CaptureKind kind;

  /// Who read it, as people see it in History; null when Den's own reader did.
  final String? reader;

  Map<String, Object?> toJson() => {'kind': kind.name, 'reader': ?reader};

  /// The origin a change recorded, or null when it has none Den understands.
  static CaptureOrigin? parse(Object? raw) {
    if (raw is! Map) return null;
    final kind = _enum(CaptureKind.values, raw['kind']);
    if (kind == null) return null;
    final reader = raw['reader'];
    return CaptureOrigin(kind, reader: reader is String && reader.isNotEmpty ? reader : null);
  }

  @override
  bool operator ==(Object other) => other is CaptureOrigin && other.kind == kind && other.reader == reader;

  @override
  int get hashCode => Object.hash(kind, reader);
}

T? _enum<T extends Enum>(List<T> values, Object? raw) =>
    raw is String ? values.firstWhereOrNull((v) => v.name == raw) : null;

/// The merged state of one record: its fields plus bookkeeping from the change log.
@immutable
class Rec {
  const Rec({
    required this.type,
    required this.id,
    required this.space,
    required this.fields,
    required this.created,
    required this.updated,
    required this.createdBy,
    required this.updatedBy,
    this.fieldTimes = const {},
  });

  final String type;
  final String id;
  final String space;
  final Map<String, Object?> fields;

  /// HLC of the change that set each field's current value. Keys of map fields written one entry
  /// at a time appear as `"<field>.<key>"`.
  final Map<String, Hlc> fieldTimes;

  /// HLC of the first valid change to this record.
  final Hlc created;

  /// HLC of the latest valid change to this record.
  final Hlc updated;

  /// Acting member of the first change (null for open check-off on a display or the hub).
  final String? createdBy;
  final String? updatedBy;

  bool get deleted => fields['_deleted'] == true;

  String str(String name, [String fallback = '']) => fields[name] as String? ?? fallback;
  String? strOrNull(String name) => fields[name] as String?;
  int integer(String name, [int fallback = 0]) => (fields[name] as num?)?.toInt() ?? fallback;
  int? intOrNull(String name) => (fields[name] as num?)?.toInt();
  bool flag(String name, [bool fallback = false]) => fields[name] as bool? ?? fallback;
  List<String> strings(String name) => [...?(fields[name] as List?)?.cast<String>()];
  Map<String, Object?> map(String name) => Map<String, Object?>.from(fields[name] as Map? ?? const {});
  List<Map<String, Object?>> maps(String name) =>
      [...?(fields[name] as List?)?.map((e) => Map<String, Object?>.from(e as Map))];
}

/// Base for typed views over a [Rec].
abstract class RecordView {
  const RecordView(this.rec);
  final Rec rec;
  String get id => rec.id;
  String get space => rec.space;
  Audience get audience => Audience.ofSpace(rec.space);
}

/// A named arrangement. Empty seats are null, other seats hold a member id or guest:label.
/// The revision is the stamp of this table alone, independent of other family changes.
@immutable
class SeatingTable {
  const SeatingTable._(this.id, this.name, this.seats, this.revision, this.head, this.foot);
  final bool head;
  final bool foot;

  final String id;
  final String name;
  final List<String?> seats;
  final String revision;
}

class Family extends RecordView {
  const Family(super.rec);
  String get name => rec.str('name');
  String get timezone => rec.str('timezone', 'UTC');
  int get weekStart => rec.integer('weekStart');
  String get founderDevice => rec.str('founderDevice');

  /// Tables by name, with a stable tie-break for two tables with the same name.
  List<SeatingTable> get tables {
    final result = <SeatingTable>[];
    for (final entry in rec.map('tables').entries) {
      final value = entry.value;
      if (value is! Map) continue; // A null entry removes just this table.
      result.add(SeatingTable._(
        entry.key,
        value['name'] as String,
        List<String?>.unmodifiable(value['seats'] as List),
        rec.fieldTimes['tables.${entry.key}']!.toString(),
        value['head'] == true, value['foot'] == true,
      ));
    }
    return result..sort((a, b) {
      final order = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
  }

  bool get captureNeedsReview => rec.str('capture', 'direct') == 'review';
  /// Achievement thresholds are independent of the spendable balance.
  int get ladderStep => rec.integer('ladderStep', 10);
  bool get pointsEnabled => rec.flag('pointsEnabled', true);

  /// The shades of people's colors everyone in the family sees; [ColorPack.bright] until a
  /// parent picks another.
  ColorPack get colors => ColorPack.parse(rec.fields['colors']);

  /// Whether parents can read this member's "Just me" items. Defaults to true.
  bool parentsSeePrivate(String memberId) =>
      (rec.map('oversight')[memberId] as Map?)?['parentsSeePrivate'] as bool? ?? true;

  /// One of a person's own settings ([OversightSetting]), or null when no parent has set it.
  /// Each is an entry of its own, `oversight.<memberId>.<setting>`, so two parents changing
  /// different settings merge, and the privacy entry keeps the shape older versions read.
  bool? setting(String memberId, String setting) {
    final v = rec.map('oversight')['$memberId.$setting'];
    return v is bool ? v : null;
  }

  /// Whether [memberId]'s reward requests wait for a parent's OK. Defaults to true; a parent
  /// can turn it off for one kid, and then a reward they can afford is theirs at once.
  bool rewardsNeedOk(String memberId) => setting(memberId, OversightSetting.rewardsNeedOk) ?? true;

  /// Whether reminders for what's given to [memberId], or to everyone, reach their own devices.
  /// On unless a parent turned it off for them.
  bool getsReminders(String memberId) => setting(memberId, OversightSetting.reminders) ?? true;

  /// Whether parents also get the reminders for what's given to [memberId]. Off unless a parent
  /// turned it on.
  bool parentsReminded(String memberId) => setting(memberId, OversightSetting.parentsReminded) ?? false;

  /// Whether [member] may change their own picture, a photo too. Parents, grown-ups and
  /// sitters always may; a kid when a parent allows it, which a teen starts out with and a
  /// younger kid doesn't.
  bool ownsPicture(Member member) {
    if (!member.isKid) return true;
    return setting(member.id, OversightSetting.ownPicture) ?? member.tier == Tier.teen;
  }

  /// Who may use the in-app assistant; off until a parent turns it on. Kids younger than
  /// [AgeGroups.assistantFrom] never do.
  AssistantPolicy get assistant => AssistantPolicy.parse(rec.map('assistant'), from: groups.assistantFrom);

  /// The family's age groups: where each starts, and from which one a kid may have the AI
  /// helper or keep things private. Parents set them.
  AgeGroups get groups => AgeGroups.parse(rec.map('groups'));
}

/// A family's age groups (`family.groups`), which parents set: the age each group starts at, and
/// the groups that rules start from. A kid's group is a parent's choice too; the ages say what
/// each group is for, and which one a kid with a birthday starts in.
class AgeGroups {
  const AgeGroups({
    this.little = defaultLittle,
    this.big = defaultBig,
    this.teen = defaultTeen,
    this.assistantFrom = Tier.big,
    this.privateFrom = Tier.teen,
  });

  static const int defaultLittle = 6, defaultBig = 9, defaultTeen = 13;

  /// The youngest and oldest a group may start at.
  static const int youngest = 2, oldest = 21;

  /// The age [Tier.little] starts at; younger is [Tier.preReader].
  final int little;

  /// The age [Tier.big] starts at.
  final int big;

  /// The age [Tier.teen] starts at.
  final int teen;

  /// The youngest group that may have the AI helper.
  final Tier assistantFrom;

  /// The youngest group that may keep things private from parents.
  final Tier privateFrom;

  /// The groups stored as [raw]; anything missing, malformed or out of order is its default.
  static AgeGroups parse(Map<String, Object?> raw) {
    int at(String key, int fallback) {
      final v = raw[key];
      return v is int && v >= youngest && v <= oldest ? v : fallback;
    }

    var little = at('little', defaultLittle), big = at('big', defaultBig), teen = at('teen', defaultTeen);
    if (!(little < big && big < teen)) (little, big, teen) = (defaultLittle, defaultBig, defaultTeen);
    Tier tier(String key, Tier fallback) => Tier.values.firstWhere((t) => t.name == raw[key], orElse: () => fallback);
    return AgeGroups(
      little: little,
      big: big,
      teen: teen,
      assistantFrom: tier('assistant', Tier.big),
      privateFrom: tier('private', Tier.teen),
    );
  }

  /// "Under 6", "6 to 8", "9 to 12", "13 or older".
  String label(Tier t) => switch (t) {
        Tier.preReader => 'Under $little',
        Tier.little => big - 1 == little ? '$little' : '$little to ${big - 1}',
        Tier.big => teen - 1 == big ? '$big' : '$big to ${teen - 1}',
        Tier.teen => '$teen or older',
      };

  /// The group a kid of [age] starts in.
  Tier forAge(int age) => age < little
      ? Tier.preReader
      : age < big
          ? Tier.little
          : age < teen
              ? Tier.big
              : Tier.teen;

  /// Whether a kid in [tier] is in [from] or older. A kid with no group counts as [Tier.big].
  static bool reaches(Tier? tier, Tier from) => (tier ?? Tier.big).index >= from.index;

  /// As `family.groups` stores it.
  Map<String, Object?> toJson() => {
        'little': little,
        'big': big,
        'teen': teen,
        'assistant': assistantFrom.name,
        'private': privateFrom.name,
      };
}

/// The per-person settings a parent keeps in `family.oversight` besides privacy, each written
/// as its own entry `oversight.<memberId>.<setting>` holding a bool.
abstract final class OversightSetting {
  /// Whether a kid's reward requests wait for a parent (default true).
  static const rewardsNeedOk = 'rewardsNeedOk';

  /// Whether a kid may change their own picture (default: teens yes, younger kids no).
  static const ownPicture = 'ownPicture';

  /// Whether reminders for what's given to a person reach their own devices (default true).
  static const reminders = 'reminders';

  /// Whether parents also get the reminders for what's given to a kid (default false).
  static const parentsReminded = 'parentsReminded';

  static const all = {rewardsNeedOk, ownPicture, reminders, parentsReminded};
}

/// The family's rules for the in-app assistant (`family.assistant`), set by a parent on their
/// own device. Off until a parent turns it on; then parents may use it, and anyone else only
/// when a parent switched it on for them, never a little kid or a pre-reader. The hub's model
/// proxy holds kids to [kidDailyLimit] requests a day and the family to [budgetCents] a month.
@immutable
class AssistantPolicy {
  const AssistantPolicy({
    this.enabled = false,
    this.members = const {},
    this.kidDailyLimit = defaultKidDailyLimit,
    this.budgetCents = defaultBudgetCents,
    this.from = Tier.big,
  });

  /// Requests a day for a kid, unless a parent sets another number.
  static const int defaultKidDailyLimit = 20;

  /// A month's budget in US cents ($5), unless a parent sets another.
  static const int defaultBudgetCents = 500;

  /// The policy stored as [raw], for kids from group [from] up; anything missing or malformed is
  /// its default.
  static AssistantPolicy parse(Map<String, Object?> raw, {Tier from = Tier.big}) {
    final members = raw['members'];
    final limit = raw['kidDailyLimit'];
    final budget = raw['budgetCents'];
    return AssistantPolicy(
      enabled: raw['enabled'] == true,
      members: {if (members is List) ...members.whereType<String>()},
      kidDailyLimit: limit is int ? limit : defaultKidDailyLimit,
      budgetCents: budget is int ? budget : defaultBudgetCents,
      from: from,
    );
  }

  /// The youngest group that may have it (the family's [AgeGroups.assistantFrom]).
  final Tier from;

  /// Whether a parent turned the assistant on.
  final bool enabled;

  /// Who besides parents may use it (member ids).
  final Set<String> members;

  /// Requests a kid may make in a day.
  final int kidDailyLimit;

  /// The family's monthly budget, in US cents.
  final int budgetCents;

  /// Whether [m] may use the assistant.
  bool allows(Member m) {
    if (!enabled) return false;
    if (m.isParent) return true;
    if (m.isKid && !AgeGroups.reaches(m.tier, from)) return false;
    return members.contains(m.id);
  }

  /// As `family.assistant` stores it.
  Map<String, Object?> toJson() => {
        'enabled': enabled,
        'members': [...members]..sort(),
        'kidDailyLimit': kidDailyLimit,
        'budgetCents': budgetCents,
      };

  @override
  bool operator ==(Object other) =>
      other is AssistantPolicy &&
      other.enabled == enabled &&
      other.kidDailyLimit == kidDailyLimit &&
      other.budgetCents == budgetCents &&
      const SetEquality<String>().equals(other.members, members);

  @override
  int get hashCode => Object.hash(enabled, kidDailyLimit, budgetCents, Object.hashAllUnordered(members));
}

class SignIn {
  const SignIn(this.kind, this.salt, this.hash);
  final String kind; // pin | pattern | none
  final String? salt;
  final String? hash;
}

class Member extends RecordView {
  const Member(super.rec);
  String get name => rec.str('name');
  Role get role => _enum(Role.values, rec.fields['role']) ?? Role.kid;
  Tier? get tier => _enum(Tier.values, rec.fields['tier']);
  Marker get marker => Marker.parse(rec.fields['marker']) ?? Marker.lavender;
  Animal get animal => _enum(Animal.values, rec.fields['animal']) ?? Animal.cat;

  /// Their [Picture]: the one chosen for them or, for a member written before pictures, the
  /// picture their animal reads as.
  String get picture {
    final raw = rec.fields['picture'];
    if (Picture.valid(raw)) return raw as String;
    final animal = _enum(Animal.values, rec.fields['animal']);
    return animal == null ? Picture.initial : Picture.forAnimal(animal);
  }

  String? get birthday => rec.strOrNull('birthday');

  /// For a sitter ([Role.guest]): the last local date (in the family's time zone) they have
  /// access, or null for no end.
  String? get until => rec.strOrNull('until');

  /// Whether a sitter's access is over on [today] (a local date): today is past [until].
  bool accessEndedOn(String today) {
    final last = until;
    return role == Role.guest && last != null && today.compareTo(last) > 0;
  }

  /// The photo record their picture shows, or null.
  String? get photo => Picture.photoIdOf(picture);

  Set<Grant> get grants =>
      rec.strings('grants').map((g) => _enum(Grant.values, g)).whereType<Grant>().toSet();
  SignIn get signIn {
    final raw = rec.map('signIn');
    return SignIn(raw['kind'] as String? ?? 'none', raw['salt'] as String?, raw['hash'] as String?);
  }

  int get order => rec.integer('order');

  /// The Google or Apple account that signs in as them (`member.account`), or null.
  AccountRef? get account => AccountRef.fromJson(rec.fields['account']);

  bool get isParent => role == Role.parent;
  bool get isKid => role == Role.kid;
}

/// A shared screen saying that someone got a person's PIN or picture pattern wrong [tries] times
/// in a row there, so the parents hear of it on their own phones. Written by the screen, for
/// nobody, and never changed.
class SignInTries extends RecordView {
  const SignInTries(super.rec);

  /// The shared screen.
  String get device => rec.str('device');

  /// Whose PIN or pattern.
  String get member => rec.str('member');
  int get tries => rec.integer('tries');

  /// When the screen said so (UTC milliseconds).
  int get at => rec.created.millis;
}

class Device extends RecordView {
  const Device(super.rec);
  String get name => rec.str('name');
  DeviceKind get kind => _enum(DeviceKind.values, rec.fields['kind']) ?? DeviceKind.phone;
  String get pubkey => rec.str('pubkey');
  String get xpub => rec.str('xpub');
  String? get member => rec.strOrNull('member');
  DeviceMode get mode => _enum(DeviceMode.values, rec.fields['mode']) ?? DeviceMode.personal;
  bool get approved => rec.flag('approved');
  String? get approvedBy => rec.strOrNull('approvedBy');
  bool get revoked => rec.flag('revoked');

  /// The last of this device's changes the device that revoked it held; see ARCHITECTURE.md,
  /// "Genesis and trust".
  int? get revokedAfter => rec.intOrNull('revokedAfter');
  DisplayLayout get layout =>
      _enum(DisplayLayout.values, rec.map('display')['layout']) ?? DisplayLayout.today;
  bool get openCheckoff => rec.map('display')['openCheckoff'] as bool? ?? false;
  bool get isShared => mode != DeviceMode.personal;
}

class EventCategory extends RecordView {
  const EventCategory(super.rec);
  String get name => rec.str('name');
  String get icon => rec.str('icon', 'calendar');
}

class EventSource {
  const EventSource(this.kind, this.ref, this.label);
  final String kind; // manual | ics | device
  final String? ref;
  final String? label;
  bool get readOnly => kind != 'manual';
}

/// The legs a ride can have, in the order Den shows them: driving there, picking up.
const List<String> rideLegs = ['to', 'from'];

class Ride {
  const Ride(this.leg, this.driver);
  final String leg; // to | from
  final String? driver;
}

/// Rides as a `rides` list holds them.
List<Ride> _ridesFromList(Object? list) => [
      for (final r in list is List ? list : const [])
        if (r is Map) Ride(r['leg'] as String? ?? 'to', r['driver'] as String?),
    ];

/// Whether a `rides` list written at [rides] came after every write of the drivers [driverTimes]
/// holds. Den writes drivers in a change of its own right after the `rides` it writes alongside
/// them, so a newer `rides` came from an older version, which knows nothing else, or (for one
/// occurrence) said which legs it has: what it says stands.
bool _ridesAfter(Hlc? rides, Iterable<Hlc> driverTimes) {
  if (rides == null) return false;
  for (final t in driverTimes) {
    if (!(rides > t)) return false;
  }
  return true;
}

class Event extends RecordView {
  const Event(super.rec);
  String get title => rec.str('title');
  String get notes => rec.str('notes');
  String get location => rec.str('location');
  String? get category => rec.strOrNull('category');
  int get start => rec.integer('start');
  int get end => rec.integer('end');
  bool get allDay => rec.flag('allDay');
  String get tz => rec.str('tz', 'UTC');
  String? get rrule => rec.strOrNull('rrule');
  List<String> get assignees => rec.strings('assignees');
  List<int> get reminders => [...?(rec.fields['reminders'] as List?)?.map((e) => (e as num).toInt())];

  /// The family link this event came through: another family's, kept here by the hub; null for
  /// the family's own.
  String? get link => rec.strOrNull('link');
  EventSource get source {
    final raw = rec.map('source');
    return EventSource(raw['kind'] as String? ?? 'manual', raw['ref'] as String?, raw['label'] as String?);
  }

  /// Ride legs and who drives each, in [rideLegs] order when they come from `drivers`.
  ///
  /// `drivers` holds one entry per leg (`drivers.to`, `drivers.from`: who drives, or null for
  /// nobody yet), so claims of different legs merge; its keys are the legs the event has. An
  /// event without `drivers` reads its `rides` list, as does one whose `rides` an older version
  /// wrote after them ([readsDrivers]).
  List<Ride> get rides {
    final drivers = rec.fields['drivers'];
    if (drivers is! Map || !readsDrivers) return _ridesFromList(rec.fields['rides']);
    return [
      for (final leg in rideLegs)
        if (drivers.containsKey(leg)) Ride(leg, drivers[leg] as String?),
    ];
  }

  /// Whether [rides] come from `drivers` rather than the `rides` list.
  bool get readsDrivers {
    if (rec.fields['drivers'] is! Map) return false;
    final times = rec.fieldTimes;
    return !_ridesAfter(times['rides'], [
      for (final t in times.entries)
        if (t.key == 'drivers' || t.key.startsWith('drivers.')) t.value,
    ]);
  }

  bool get countdown => rec.flag('countdown');
}

class EventException extends RecordView {
  const EventException(super.rec);
  String get event => rec.str('event');
  int get occurrence => rec.integer('occurrence');
  bool get cancelled => rec.flag('cancelled');
  Map<String, Object?> get patch => rec.map('patch');

  /// When the one leg's driver was set for this occurrence (`patch.drivers.<leg>`), if it is.
  Hlc? _legTime(String leg) =>
      rec.map('patch')['drivers.$leg'] == null ? null : rec.fieldTimes['patch.drivers.$leg'] ?? rec.fieldTimes['patch'];

  /// Whether `patch.rides` gives this occurrence's rides whole: it was written after every
  /// per-leg driver (`patch.drivers.<leg>`), by an older version or to change which legs this
  /// one occurrence has.
  bool get ridesWhole {
    if (rec.map('patch')['rides'] is! List) return false;
    final times = rec.fieldTimes;
    return _ridesAfter(times['patch.rides'] ?? times['patch'], [
      for (final leg in rideLegs) ?_legTime(leg),
    ]);
  }

  /// This occurrence's rides, over the series' [series]. Each leg's driver may be set for this
  /// occurrence alone (`patch.drivers.<leg>`: a member id, or `""` for nobody this time; null or
  /// unset follows the series), and such a leg is there even when the series has none. When
  /// [ridesWhole], `patch.rides` says them all instead.
  List<Ride> rides(List<Ride> series) {
    final patch = rec.map('patch');
    return ridesWhole ? _ridesFromList(patch['rides']) : ridesOver(series, patch);
  }

  /// The rides of an occurrence whose [patch] sets drivers per leg (`drivers.<leg>`), over the
  /// series' [series].
  static List<Ride> ridesOver(List<Ride> series, Map<String, Object?> patch) {
    final own = {
      for (final leg in rideLegs)
        if (patch['drivers.$leg'] case final String driver) leg: driver.isEmpty ? null : driver,
    };
    if (own.isEmpty) return series;
    final legs = {for (final r in series) r.leg};
    return [
      for (final r in series) own.containsKey(r.leg) ? Ride(r.leg, own[r.leg]) : r,
      for (final e in own.entries)
        if (!legs.contains(e.key)) Ride(e.key, e.value),
    ];
  }
}

/// Who a chore belongs to.
sealed class ChoreOwner {
  const ChoreOwner();
  static ChoreOwner parse(Map<String, Object?> raw) => switch (raw['kind']) {
        'member' => OwnerMember(raw['id']! as String),
        'rotation' => OwnerRotation(
            [...(raw['ids']! as List).cast<String>()],
            raw['every'] as String? ?? 'week',
            raw['anchor']! as String,
          ),
        _ => const OwnerAnyone(),
      };
  Map<String, Object?> toJson();
}

class OwnerMember extends ChoreOwner {
  const OwnerMember(this.id);
  final String id;
  @override
  Map<String, Object?> toJson() => {'kind': 'member', 'id': id};
}

class OwnerAnyone extends ChoreOwner {
  const OwnerAnyone();
  @override
  Map<String, Object?> toJson() => {'kind': 'anyone'};
}

class OwnerRotation extends ChoreOwner {
  const OwnerRotation(this.ids, this.every, this.anchor);
  final List<String> ids;
  final String every; // day | week
  final String anchor; // local date the rotation starts on ids[0]
  @override
  Map<String, Object?> toJson() => {'kind': 'rotation', 'ids': ids, 'every': every, 'anchor': anchor};
}

/// When a chore happens: a recurrence rule from a start date, or once on a date.
class ChoreSchedule {
  const ChoreSchedule.repeating(String this.rrule, String this.start) : once = null;
  const ChoreSchedule.once(String this.once)
      : rrule = null,
        start = null;
  final String? rrule;
  final String? start;
  final String? once;

  static ChoreSchedule parse(Map<String, Object?> raw) => raw['once'] != null
      ? ChoreSchedule.once(raw['once']! as String)
      : ChoreSchedule.repeating(raw['rrule'] as String? ?? 'FREQ=DAILY', raw['start'] as String? ?? '1970-01-01');

  Map<String, Object?> toJson() => once != null ? {'once': once} : {'rrule': rrule, 'start': start};
}

class ChoreStep {
  const ChoreStep({required this.id, required this.text, this.owner, this.points = 0, this.icon});
  final String id;
  final String text;
  final String? owner;
  final int points;

  /// A chore pictogram key ([PictogramKeys.chores]) shown to people who can't read yet.
  final String? icon;

  static ChoreStep parse(Map<String, Object?> raw) => ChoreStep(
        id: raw['id']! as String,
        text: raw['text'] as String? ?? '',
        owner: raw['owner'] as String?,
        points: (raw['points'] as num?)?.toInt() ?? 0,
        icon: raw['icon'] as String?,
      );

  Map<String, Object?> toJson() =>
      {'id': id, 'text': text, 'owner': owner, 'points': points, if (icon != null) 'icon': icon};
}

class Chore extends RecordView {
  const Chore(super.rec);
  String get title => rec.str('title');
  String get notes => rec.str('notes');
  String get icon => rec.str('icon', 'check');
  ChoreOwner get owner => ChoreOwner.parse(rec.map('owner'));
  ChoreSchedule get schedule => ChoreSchedule.parse(rec.map('schedule'));
  String? get dueTime => rec.strOrNull('dueTime');
  int get points => rec.integer('points');
  List<ChoreStep> get steps => rec.maps('steps').map(ChoreStep.parse).toList();
  List<int> get reminders => [...?(rec.fields['reminders'] as List?)?.map((e) => (e as num).toInt())];
  bool get active => rec.flag('active', true);
}

class Completion extends RecordView {
  const Completion(super.rec);
  String get chore => rec.str('chore');
  String get date => rec.str('date');
  bool get done => rec.flag('done');
  String? get doneBy => rec.strOrNull('doneBy');

  /// One-day owner override (a swap).
  String? get owner => rec.strOrNull('owner');

  /// stepId -> member who checked it; unchecked steps are absent or null.
  Map<String, String?> get steps =>
      rec.map('steps').map((k, v) => MapEntry(k, v as String?));

  /// What the chore was worth when it was done, or null for a completion from before Den kept
  /// that (it is worth what the chore is worth now).
  int? get points => rec.intOrNull('points');

  /// stepId -> what the step was worth when it was checked; steps absent here are worth what
  /// they are worth now.
  Map<String, int> get stepPoints => {
        for (final e in rec.map('stepPoints').entries)
          if (e.value is num) e.key: (e.value as num).toInt(),
      };

  static String idFor(String choreId, String date) => '$choreId@$date';
}

class Adjustment extends RecordView {
  const Adjustment(super.rec);
  String get member => rec.str('member');
  int get delta => rec.integer('delta');
  String get reason => rec.str('reason');
  String? get by => rec.strOrNull('by');
}

class Goal extends RecordView {
  const Goal(super.rec);
  String get title => rec.str('title');
  GoalMode get mode => _enum(GoalMode.values, rec.fields['mode']) ?? GoalMode.target;
  int get target => rec.integer('target', 1);
  List<String>? get members => rec.fields['members'] == null ? null : rec.strings('members');
  String get start => rec.str('start');
  String? get end => rec.strOrNull('end');
  GoalRepeat get repeat => _enum(GoalRepeat.values, rec.fields['repeat']) ?? GoalRepeat.none;
  String get reward => rec.str('reward');
}

class Reward extends RecordView {
  const Reward(super.rec);
  String get title => rec.str('title');
  int get cost => rec.integer('cost');
  String get icon => rec.str('icon', 'gift');
  bool get needsApproval => rec.flag('needsApproval', true);
  bool get active => rec.flag('active', true);
}

class Redemption extends RecordView {
  const Redemption(super.rec);
  String get reward => rec.str('reward');
  String get member => rec.str('member');
  int get cost => rec.integer('cost');
  RedemptionStatus get status =>
      _enum(RedemptionStatus.values, rec.fields['status']) ?? RedemptionStatus.requested;
  String? get decidedBy => rec.strOrNull('decidedBy');
}

class DenList extends RecordView {
  const DenList(super.rec);
  String get title => rec.str('title');
  String get icon => rec.str('icon', kind.name);
  ListKind get kind => _enum(ListKind.values, rec.fields['kind']) ?? ListKind.checklist;
  ListLifecycle get lifecycle =>
      _enum(ListLifecycle.values, rec.fields['lifecycle']) ?? ListLifecycle.running;
  String? get needBy => rec.strOrNull('needBy');
  String? get event => rec.strOrNull('event');
  bool get pinned => rec.flag('pinned');
  String get order => rec.str('order', 'm');

  /// The family link this list came through: another family's, kept here by the hub; null for
  /// the family's own.
  String? get link => rec.strOrNull('link');
}

class Item extends RecordView {
  const Item(super.rec);
  String get list => rec.str('list');
  String get text => rec.str('text');
  String? get qty => rec.strOrNull('qty');
  String? get store => rec.strOrNull('store');
  bool get checked => rec.flag('checked');
  String? get checkedBy => rec.strOrNull('checkedBy');
  String get order => rec.str('order', 'm');
  bool get toGroceries => rec.flag('toGroceries');
}

enum ConnectionKind { token, oauth }

enum ConnectionStatus { pending, active, revoked }

/// Scopes for AI and automation connections. `read` covers every read.
enum Scope { read, calendar, chores, lists, points, admin }

/// An AI or automation client allowed to use the hub's API or MCP server. Lives in space `p`.
class Connection extends RecordView {
  const Connection(super.rec);
  String get label => rec.str('label');
  ConnectionKind get kind => _enum(ConnectionKind.values, rec.fields['kind']) ?? ConnectionKind.token;
  Set<Scope> get scopes =>
      rec.strings('scopes').map((s) => _enum(Scope.values, s)).whereType<Scope>().toSet();

  /// Whose permissions the connection acts with. Connections approved before every one was
  /// bound to a person have none: they act as the parent who let them in
  /// ([Den.connectionActsAs]).
  String? get member => rec.strOrNull('member');

  /// The time zone the connection's person lives in, when a parent set one that differs from
  /// the family's: answers say which zone their times are in. Null is the family's.
  String? get tz => rec.strOrNull('tz');

  /// SHA-256 hex of the bearer token (token connections, and OAuth access tokens once issued).
  String? get tokenHash => rec.strOrNull('tokenHash');
  String? get client => rec.strOrNull('client');
  ConnectionStatus get status =>
      _enum(ConnectionStatus.values, rec.fields['status']) ?? ConnectionStatus.pending;
  int? get expires => rec.intOrNull('expires');
}

/// How much another family may do with something shared with it.
enum ShareLevel {
  /// They see it.
  see,

  /// They see it and change it, as the family does.
  edit,
}

/// What a family link shares: the family's calendar (its Everyone events), or one list.
abstract final class Shared {
  /// The key for the calendar in [FamilyLink.share] and [FamilyLink.theirs]; any other key is a
  /// list's id.
  static const calendar = 'calendar';
}

/// Where a family link stands.
enum LinkStatus {
  /// Made, and waiting for the other family to accept it.
  waiting,

  /// Both families' hubs know each other and keep what's shared in step.
  linked,

  /// A parent of either family ended it; nothing is shared any more.
  ended,
}

/// A link with another family: made by a parent, accepted by a parent of the other family. The
/// two families' hubs then keep what each shares with the other in step, over whatever address
/// reaches the other hub (the home network, a VPN, the internet).
class FamilyLink extends RecordView {
  const FamilyLink(super.rec);

  /// The other family's name, once they accepted.
  String get name => rec.str('name');

  /// The other family's id, once they accepted.
  String? get peer => rec.strOrNull('peer');

  LinkStatus get status => _enum(LinkStatus.values, rec.fields['status']) ?? LinkStatus.waiting;

  /// What this family shares with them: [Shared.calendar] or a list id, and how much.
  Map<String, ShareLevel> get share => _levels(rec.map('share'));

  /// What they share with this family, as their hub says.
  Map<String, ShareLevel> get theirs => _levels(rec.map('theirs'));

  /// What went wrong reaching their hub last time, or null.
  String? get problem => rec.strOrNull('problem');

  static Map<String, ShareLevel> _levels(Map<String, Object?> raw) => {
        for (final e in raw.entries) e.key: ?_enum(ShareLevel.values, e.value),
      };
}

class Subscription extends RecordView {
  const Subscription(super.rec);
  String get url => rec.str('url');
  String get label => rec.str('label');
  String? get category => rec.strOrNull('category');
  String? get assignee => rec.strOrNull('assignee');
  String get targetSpace => rec.str('space', Space.family);
  List<String> get include => rec.strings('include');
  List<String> get exclude => rec.strings('exclude');
  bool get skipAllDay => rec.flag('skipAllDay');
  String get status => rec.str('status');
}

/// A person's small photo (`photo` records, space `f`): a 256 px square JPEG or WebP of at most
/// [maxBytes], made small on the device that took it. A photo never changes; a new picture is a
/// new record, and the member's `picture` names the one in use (`photo:<id>`).
class Photo extends RecordView {
  const Photo(super.rec);

  /// The photo's side, in pixels.
  static const int side = 256;

  /// The most a photo may weigh, encoded.
  static const int maxBytes = 40 * 1024;

  static const String jpeg = 'image/jpeg';
  static const String webp = 'image/webp';

  /// Whose photo it is.
  String get member => rec.str('member');

  /// `image/jpeg` or `image/webp`.
  String get mime => rec.str('mime', jpeg);

  /// The encoded image, base64 (standard alphabet, padded).
  String get data => rec.str('data');
}
