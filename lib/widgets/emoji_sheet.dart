import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../services/settings_controller.dart';

const quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

const _groups = <(String, String)>[
  ('😀', '😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 😉 😊 😇 🥰 😍 🤩 😘 😗 😚 😙 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🤫 🤔 🤐 🤨 😐 😑 😶 😏 😒 🙄 😬 🤥 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 🤯 🤠 🥳 😎 🤓 🧐 😕 😟 🙁 😮 😯 😲 😳 🥺 😦 😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 💩 🤡 👻 👽 🤖 😺 😸 😹 😻 😼 😽 🙀 😿 😾'),
  ('👋', '👋 🤚 ✋ 🖖 👌 🤏 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 👂 👃 🧠 👀 👅 👄 👶 👦 👧 👨 👩 👴 👵 🙍 🙎 🙅 🙆 💁 🙋 🙇 🤦 🤷 👮 👷 👸 🤴 👳 🧕 🤵 👰 💃 🕺 🚶 🏃 👫 👪 🗣️ 👤 👥 👣'),
  ('❤️', '❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 💯 💢 💥 💫 💦 💨 💬 💭 💤 ✨ ⭐ 🌟 ⚡ 🔥 🎉 🎊 ✅ ❌ ❓ ❗ ⚠️ 🚫 ♻️ 🔔 🎵 🎶'),
  ('🐶', '🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🙈 🙉 🙊 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🐺 🐴 🦄 🐝 🐛 🦋 🐌 🐞 🐢 🐍 🐙 🦀 🐠 🐬 🐳 🦈 🐘 🐪 🐐 🐑 🌵 🎄 🌲 🌴 🌱 🍀 🌷 🌹 🌺 🌸 🌼 🌻 🌞 🌝 🌙 ☀️ ⛅ ☁️ 🌧️ ⛈️ ❄️ 🌈 🌊'),
  ('🍔', '🍏 🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🥑 🌶️ 🌽 🥕 🥔 🍞 🧀 🥚 🍳 🥞 🍗 🍖 🍔 🍟 🍕 🥪 🌮 🥗 🍝 🍜 🍲 🍛 🍣 🍚 🍦 🍰 🎂 🍮 🍭 🍬 🍫 🍿 🍩 🍪 🥛 ☕ 🍵 🥤'),
  ('⚽', '⚽ 🏀 🏈 ⚾ 🎾 🏐 🏉 🎱 🏓 🏸 🏏 🏑 🥊 🥋 ⛸️ 🎣 🎽 🏋️ 🤸 🚴 🏆 🥇 🥈 🥉 🏅 🎖️ 🎫 🎨 🎬 🎤 🎧 🎼 🎹 🥁 🎷 🎺 🎸 🎻 🎲 ♟️ 🎯 🎳 🎮 🧩'),
  ('🚗', '🚗 🚕 🚌 🚓 🚑 🚒 🚚 🚜 🏍️ 🚲 🛴 ✈️ 🚀 🚁 ⛵ 🚢 🚂 🚇 🗺️ 🗽 🗼 🏰 🕌 🕋 ⛺ 🏠 🏡 🏢 🏥 🏦 🏫 🌃 🌅 🌇 ⌚ 📱 💻 🖨️ 📷 🎥 📞 📺 ⏰ 💡 🔋 💸 💵 💳 💎 🔧 🔨 🔑 🔒 🎁 🎈 📚 📖 ✏️ 📝 📌 📎 ✂️ 🇵🇰'),
];

/// Full emoji picker with recent ones first. Returns the chosen emoji.
Future<String?> showEmojiSheet(BuildContext context) async {
  final settings = context.read<SettingsController>();
  final e = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _EmojiSheet(recent: settings.recentEmoji),
  );
  if (e != null) settings.addRecentEmoji(e);
  return e;
}

class _EmojiSheet extends StatelessWidget {
  const _EmojiSheet({required this.recent});
  final List<String> recent;

  @override
  Widget build(BuildContext context) {
    final tabs = [if (recent.isNotEmpty) ('🕘', recent.join(' ')), ..._groups];
    return DefaultTabController(
      length: tabs.length,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .55,
        child: Column(children: [
          TabBar(
            dividerColor: Colors.transparent,
            indicatorColor: AppColors.primary,
            labelPadding: EdgeInsets.zero,
            tabs: [for (final t in tabs) Tab(child: Text(t.$1, style: const TextStyle(fontSize: 21)))],
          ),
          Expanded(
            child: TabBarView(children: [
              for (final t in tabs)
                GridView.extent(
                  maxCrossAxisExtent: 52,
                  padding: const EdgeInsets.all(12),
                  children: [
                    for (final e in t.$2.split(' '))
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pop(context, e),
                        child: Center(child: Text(e, style: const TextStyle(fontSize: 28))),
                      ),
                  ],
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
