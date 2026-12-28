// What yab adds to Prism (CodeInk.swift): code as runs of one ink each,
// flat, [length, ink, length, ink, …], lengths in UTF-16 as NSString counts.
// The inks are CodeInk.Ink's, by number; 0 is the words' own.
var yabInk = (function () {
  var PLAIN = 0, COMMENT = 1, KEYWORD = 2, STRING = 3, VALUE = 4, CALL = 5, TYPE = 6, TAG = 7, ADDED = 8, REMOVED = 9;
  var inks = Object.create(null);
  function put(ink, names) { names.split(' ').forEach(function (name) { inks[name] = ink; }); }
  put(COMMENT, 'comment prolog doctype cdata shebang hashbang doc-comment blockquote');
  put(KEYWORD, 'keyword atrule important rule directive control-flow statement preprocessor');
  put(STRING, 'string char character attr-value regex regex-source url template-string string-literal triple-quoted-string heredoc code');
  put(VALUE, 'number boolean constant symbol literal nil null attr-name property key label decorator annotation attribute parameter-name entity title color hexcode unit');
  put(CALL, 'function function-definition function-name method macro command');
  put(TYPE, 'class-name builtin namespace type type-definition variable environment');
  put(TAG, 'tag selector');
  put(ADDED, 'inserted inserted-sign inserted-arrow');
  put(REMOVED, 'deleted deleted-sign deleted-arrow');
  put(PLAIN, 'interpolation operator script style embedded-code');

  function ink(token, over) {
    // Marks inside a string or a comment are part of it.
    if (token.type === 'punctuation') return over === STRING || over === COMMENT || over === ADDED || over === REMOVED ? over : PLAIN;
    var names = [token.type].concat(token.alias || []);
    for (var i = 0; i < names.length; i++) {
      if (/^language-/.test(names[i])) return PLAIN;
      if (names[i] in inks) return inks[names[i]];
    }
    return over;
  }

  return function (code, language) {
    var grammar = Prism.languages[language];
    if (!grammar) return [];
    var out = [];
    function put(length, ink) {
      if (!length) return;
      if (out.length && out[out.length - 1] === ink) out[out.length - 2] += length;
      else out.push(length, ink);
    }
    function walk(part, over) {
      if (typeof part === 'string') put(part.length, over);
      else if (Array.isArray(part)) part.forEach(function (each) { walk(each, over); });
      else walk(part.content, ink(part, over));
    }
    // As Prism.highlight has it, so a template's own hooks run.
    var env = { code: code, grammar: grammar, language: language };
    Prism.hooks.run('before-tokenize', env);
    env.tokens = Prism.tokenize(env.code, env.grammar);
    Prism.hooks.run('after-tokenize', env);
    walk(env.tokens, PLAIN);
    return out;
  };
})();
