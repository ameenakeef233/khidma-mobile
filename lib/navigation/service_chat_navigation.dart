import 'package:flutter/material.dart';

import '../models/unified_conversation.dart';
import '../pages/carpool_chat_page.dart';
import '../pages/community_page.dart';
import '../pages/chat_page.dart';
import '../pages/delivery_chat_page.dart';
import '../pages/marketplace_chat_page.dart';

String serviceChatLabel(String type) => switch (type) {
  'marketplace' => 'Marketplace',
  'carpool' => 'Carpool',
  'delivery' => 'Delivery',
  _ => 'Private ride',
};

IconData serviceChatIcon(String type) => switch (type) {
  'marketplace' => Icons.storefront_outlined,
  'carpool' => Icons.groups_outlined,
  'delivery' => Icons.delivery_dining_outlined,
  _ => Icons.directions_car_outlined,
};

Widget serviceChatPage(UnifiedConversation conversation, String name) =>
    switch (conversation.sourceType) {
      'person' => CampusConversationPage(
        peerId: conversation.otherPartyId,
        title: name,
      ),
      'marketplace' => MarketplaceChatPage(
        orderId: conversation.conversationId,
        otherPartyName: name,
        otherPartyId: conversation.otherPartyId,
      ),
      'carpool' => CarpoolChatPage(
        bookingId: conversation.conversationId,
        otherPartyName: name,
        otherPartyId: conversation.otherPartyId,
      ),
      'delivery' => DeliveryChatPage(
        requestId: conversation.conversationId,
        otherPartyName: name,
        otherPartyId: conversation.otherPartyId,
      ),
      _ => ChatPage(
        bookingId: conversation.conversationId,
        otherPartyName: name,
        otherPartyId: conversation.otherPartyId,
      ),
    };
