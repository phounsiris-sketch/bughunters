/// True when [s] has Lao script (U+0E80-U+0EFF): such text gets no uppercase and no letter-spacing (css `:lang(lo)`).
bool hasLao(String s) => RegExp(r'[຀-໿]').hasMatch(s);
