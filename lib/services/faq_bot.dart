import 'fare_service.dart';

class BotReply {
  const BotReply(this.text, this.suggestions);
  final String text;
  final List<String> suggestions;
}

class _Entry {
  const _Entry({
    required this.title,
    required this.keywords,
    required this.answer,
    this.followUps = const [],
    this.driverOnly = false,
  });
  final String title;
  final List<String> keywords;
  final String answer;
  final List<String> followUps;
  final bool driverOnly;
}

abstract final class FaqBot {
  static const greeting =
      'Hi! I\'m the Khidma assistant. Ask me anything about rides, carpool, '
      'delivery, payments or the marketplace, or pick a topic below.';

  static final _fareText =
      'Private rides and delivery fees use the same formula:\n\n'
      'RM ${FareService.baseFare.toStringAsFixed(2)} + '
      '(distance in km × RM ${FareService.perKmRate.toStringAsFixed(2)})\n'
      'Minimum fare: RM ${FareService.minimumFare.toStringAsFixed(2)}.\n\n'
      'Example: 5 km = RM ${FareService.estimate(5).toStringAsFixed(2)}. '
      'The price is shown before you book and does not change after.';

  static final List<_Entry> _entries = [
    _Entry(
      title: 'How is the fare calculated?',
      keywords: ['fare', 'price', 'harga', 'tambang', 'cost', 'charge', 'rate',
        'per km', 'berapa', 'how much', 'mahal', 'murah'],
      answer: _fareText,
      followUps: ['How do I pay?', 'How does carpool work?'],
    ),
    const _Entry(
      title: 'How do I book a ride?',
      keywords: ['book', 'booking', 'ride', 'request car', 'tempah', 'naik',
        'solo', 'grab', 'ehailing', 'e-hailing', 'taxi', 'kereta'],
      answer:
          '1. Open Transport and choose Private Ride.\n'
          '2. Choose your pickup time, pickup and destination.\n'
          '3. Check the distance, time and fare.\n'
          '4. Tap REQUEST CAR. We will find a driver for you.\n\n'
          'You need at least one active driver to request.',
      followUps: ['Why can\'t I find a driver?', 'How do I cancel?'],
    ),
    const _Entry(
      title: 'Why can\'t I find a driver?',
      keywords: ['no driver', 'tiada driver', 'waiting', 'lama', 'finding driver',
        'cannot find', 'cant find', 'tak jumpa', 'driver tak datang', 'stuck'],
      answer:
          'Drivers only see your request when they are set to Active. If the '
          'badge says "No drivers", nobody is online right now.\n\n'
          'Try again in a few minutes, or schedule a later pickup time. You can '
          'also cancel and try Carpool instead.',
      followUps: ['How do I cancel?', 'How does carpool work?'],
    ),
    const _Entry(
      title: 'How do I cancel?',
      keywords: ['cancel', 'batal', 'batalkan', 'undo', 'refund'],
      answer:
          'Rides: you can cancel while we are finding a driver, and after a '
          'driver accepts but before the trip starts. Once the trip is in '
          'progress, it cannot be cancelled.\n\n'
          'Delivery: you can cancel while we are finding a runner.\n\n'
          'Carpool: open the ride and tap "Cancel request" while it is pending.',
      followUps: ['What is the SOS button?', 'How do I pay?'],
    ),
    const _Entry(
      title: 'How does carpool work?',
      keywords: ['carpool', 'seat', 'join', 'tumpang', 'share', 'kongsi'],
      answer:
          'Carpool is a shared ride posted by a driver.\n\n'
          '1. Open E-Hailing, then Carpool.\n'
          '2. Pick a ride and tap "Request 1 seat".\n'
          '3. Wait for the driver to approve.\n'
          '4. After approval you can chat, see the driver\'s distance and pay.\n\n'
          'The price per seat is set automatically: the trip fare is split '
          'between the seats.',
      followUps: ['How is the fare calculated?', 'How do I pay?'],
    ),
    const _Entry(
      title: 'How does delivery work?',
      keywords: ['delivery', 'runner', 'hantar barang', 'order food', 'food',
        'makanan', 'parcel', 'beli barang', 'essentials'],
      answer:
          '1. Open the Delivery tab and choose a type.\n'
          '2. Describe what you need, set your maximum item budget (Food and '
          'Essentials) and choose pickup and destination.\n'
          '3. A runner accepts and buys the items. They add the real price and '
          'a receipt photo.\n'
          '4. If the price is above your budget you can approve or decline.\n'
          '5. The runner delivers. You pay the items plus the delivery fee when '
          'you receive your order.',
      followUps: ['What is the item budget?', 'How do I pay?'],
    ),
    const _Entry(
      title: 'What is the item budget?',
      keywords: ['budget', 'bajet', 'over budget', 'approve', 'receipt', 'resit',
        'item price', 'harga barang'],
      answer:
          'The item budget is the most you are willing to pay for the items. '
          'If the real price is higher, the runner cannot continue until you '
          'approve it. Every purchase needs a receipt photo, which you can see '
          'in the delivery details.',
      followUps: ['How does delivery work?', 'How do I cancel?'],
    ),
    const _Entry(
      title: 'How do I pay?',
      keywords: ['pay', 'payment', 'bayar', 'cash', 'tunai', 'online', 'paid',
        'pembayaran', 'duit', 'card', 'fpx'],
      answer:
          'You can pay online with the "Pay now" button, or pay the driver in '
          'cash and the driver marks it as paid.\n\n'
          'Delivery: you pay the delivery fee plus the item price after the '
          'order is completed.',
      followUps: ['How is the fare calculated?', 'How do I cancel?'],
    ),
    const _Entry(
      title: 'What is the SOS button?',
      keywords: ['sos', 'emergency', 'kecemasan', 'safety', 'bahaya', 'selamat',
        'danger', 'help me'],
      answer:
          'SOS alerts for emergencies. It appears once your trip has started, '
          'because that is when you are with the driver. Use it only if you '
          'feel unsafe.',
      followUps: ['How do I cancel?', 'How do I book a ride?'],
    ),
    const _Entry(
      title: 'How do I sell on the Marketplace?',
      keywords: ['sell', 'jual', 'listing', 'marketplace', 'buy', 'beli', 'cod',
        'meetup', 'wishlist', 'like', 'sold'],
      answer:
          'Selling: open Marketplace, tap "Sell", add photos, price, category '
          'and a deal method (meetup, COD or delivery).\n\n'
          'Buying: open an item and follow the deal method the seller chose. '
          'Tap the heart to save items to your wishlist. You can follow your '
          'purchases and sales under My Activity, Market.',
      followUps: ['How do I pay?', 'How do notifications work?'],
    ),
    const _Entry(
      title: 'How do notifications work?',
      keywords: ['notification', 'notifikasi', 'inbox', 'noti', 'chat', 'banner',
        'alert', 'mesej', 'message'],
      answer:
          'Updates appear as a banner at the top of the screen and are saved in '
          'Notifications (the bell icon). All personal, group, ride, delivery '
          'and marketplace chats are together in Community.',
      followUps: ['How do I book a ride?', 'How do I pay?'],
    ),
    const _Entry(
      title: 'How do I become a driver?',
      keywords: ['become driver', 'register driver', 'jadi driver', 'daftar driver',
        'driver register', 'be a driver', 'earn', 'cari duit'],
      answer:
          'Go to Profile and tap "Register as Driver", then complete the form. '
          'After that, switch the Active toggle on in Profile to start receiving '
          'bookings.',
      followUps: ['How do I accept jobs?', 'How do I withdraw earnings?'],
    ),
    const _Entry(
      title: 'How do I accept jobs?',
      keywords: ['accept', 'terima', 'active', 'offline', 'online', 'job',
        'start trip', 'complete trip', 'mula trip'],
      answer:
          '1. Turn Active on in Profile.\n'
          '2. New requests appear as a banner (Accept or Ignore) and as a '
          '"New booking" card on Home.\n'
          '3. After accepting, use Navigate to reach the pickup, then START '
          'TRIP once the passenger is in, and COMPLETE TRIP at the destination.',
      followUps: ['How do I withdraw earnings?', 'How do I become a driver?'],
      driverOnly: true,
    ),
    const _Entry(
      title: 'How do I withdraw earnings?',
      keywords: ['withdraw', 'earnings', 'tarik', 'pendapatan', 'bank', 'balance',
        'duit masuk'],
      answer:
          'Open Profile, check your Available Balance and tap "Request '
          'Withdrawal". Enter the amount and bank details. You can cancel a '
          'request while it is still pending.',
      followUps: ['How do I accept jobs?'],
      driverOnly: true,
    ),
    const _Entry(
      title: 'How do I edit my profile or delete my account?',
      keywords: ['profile', 'account', 'delete', 'padam', 'edit', 'password',
        'akaun', 'name', 'nama', 'avatar', 'photo'],
      answer:
          'Open Profile. Tap your photo to change it, "Edit Profile" to change '
          'your name, or "Delete Account" to remove your account permanently. '
          'Deleting cannot be undone.',
      followUps: ['How do I become a driver?'],
    ),
  ];

  static List<String> topics({required bool isDriver}) => _entries
      .where((e) => isDriver || !e.driverOnly)
      .take(6)
      .map((e) => e.title)
      .toList();

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r"[^a-z0-9\s'-]"), ' ');

  static BotReply reply(String input, {required bool isDriver}) {
    final text = _norm(input).trim();
    final pool = _entries.where((e) => isDriver || !e.driverOnly).toList();

    // chip ditekan: padan tajuk tepat
    for (final e in pool) {
      if (_norm(e.title).trim() == text) {
        return BotReply(e.answer, e.followUps);
      }
    }

    const hello = ['hi', 'hello', 'hai', 'hey', 'salam', 'assalamualaikum'];
    const thanks = ['thanks', 'thank you', 'terima kasih', 'tq', 'thx'];
    final tokens = text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    if (thanks.any(text.contains)) {
      return BotReply('You\'re welcome! Anything else I can help with?',
          topics(isDriver: isDriver).take(3).toList());
    }
    if (tokens.length <= 2 && tokens.any(hello.contains)) {
      return BotReply(greeting, topics(isDriver: isDriver));
    }

    _Entry? best;
    var bestScore = 0;
    for (final e in pool) {
      var score = 0;
      for (final k in e.keywords) {
        if (k.contains(' ')) {
          if (text.contains(k)) score += 3;
        } else if (tokens.any(
          (t) => t == k || (k.length > 3 && t.startsWith(k)),
        )) {
          score += 2;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        best = e;
      }
    }

    if (best != null && bestScore >= 2) {
      return BotReply(best.answer, best.followUps);
    }
    return BotReply(
      'Sorry, I couldn\'t find an answer to that. Try rephrasing with a few '
      'keywords (for example "cancel ride" or "delivery fee"), or pick a topic '
      'below.',
      topics(isDriver: isDriver),
    );
  }
}