// Android draws a yellow rectangle over fields the system autofills. It is
// square, so it spills past our squircle corners and covers the text. This
// turns it off in our builds (the filled value is the signal). Expo Go keeps
// the system highlight; there TextField keeps the input inset so the
// rectangle stays inside the field. See docs/guidelines/design.md (Forms).
const { withAndroidStyles, AndroidConfig } = require("expo/config-plugins");

module.exports = function withAutofillHighlight(config) {
  return withAndroidStyles(config, (cfg) => {
    const theme = AndroidConfig.Styles.getAppThemeGroup(cfg.modResults);
    cfg.modResults = AndroidConfig.Styles.assignStylesValue(cfg.modResults, {
      add: true,
      parent: theme,
      name: "android:autofilledHighlight",
      value: "@android:color/transparent",
    });
    return cfg;
  });
};
