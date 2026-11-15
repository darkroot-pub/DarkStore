# v15 – support link, help centre, gradual rollout (store app)

- **Suspension page**: "Contact support on Telegram @davidstha01" button (+ e-mail / website / extra link when set),
  response note, editable title and message, and "Copy my account details" for the support chat.
  If the admin settings cannot be read, the page still shows t.me/davidstha01.
- **Settings > About > Help & support** (`/help`): the admin's FAQ as expandable answers + the same contact buttons,
  privacy and terms links.
- **Feature switches with gradual rollout**: Submit / Chat / Reviews can be given to 0-100% of people. The same
  people every time (stable bucket from the user id); raise the percentage step by step.
- Settings read live from `app_config`: `supportConfig` (row already created with t.me/davidstha01), `faqConfig`, `featureFlags`.

New: `data/models/support_config.dart`, `faq_config.dart`, `widgets/support_buttons.dart`,
`core/utils/open_link.dart`, `features/help/.../help_screen.dart`. Changed: suspension screen, settings, router,
`feature_flags.dart`, translations (+14 keys, English/Nepali/Hindi). Not compiled here (no Flutter SDK).
