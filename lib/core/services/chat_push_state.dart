/// Which 1:1 chat is on screen right now. While that chat is open (and the app
/// is in the foreground) its push notifications are not drawn.
class ChatPushState {
  ChatPushState._();

  /// Chat id (`uidA__uidB`) of the conversation screen that is open.
  static String activeChatId = '';

  /// True only while the app itself is on screen (lifecycle `resumed`).
  /// A chat left open and then sent to the background must notify again.
  static bool appInForeground = true;

  /// The user is looking at [chatId] right now.
  static bool isViewing(String chatId) =>
      chatId.isNotEmpty && appInForeground && activeChatId == chatId;
}
