enum CommandClass { read, write, execute }

extension CommandClassLabel on CommandClass {
  String get letter => switch (this) {
        CommandClass.read => 'r',
        CommandClass.write => 'w',
        CommandClass.execute => 'x',
      };

  String get label => switch (this) {
        CommandClass.read => 'read',
        CommandClass.write => 'write',
        CommandClass.execute => 'execute',
      };
}

class CommandVerdict {
  const CommandVerdict({
    required this.commandClass,
    this.usesSudo = false,
    this.forbidden,
    this.interactive,
  });

  final CommandClass commandClass;
  final bool usesSudo;

  final String? forbidden;

  final String? interactive;
}

CommandVerdict classifyCommand(String command, {bool windows = false}) {
  final trimmed = command.trim();
  if (trimmed.isEmpty) {
    return const CommandVerdict(
        commandClass: CommandClass.execute, forbidden: 'empty command');
  }
  final forbidden = _forbiddenReason(trimmed);
  if (forbidden != null) {
    return CommandVerdict(
        commandClass: CommandClass.execute, forbidden: forbidden);
  }

  var result = CommandClass.read;
  var sudo = false;
  String? interactive;

  void raise(CommandClass c) {
    if (c.index > result.index) result = c;
  }

  final segments = <String>[];
  final unparsable = !_splitSegments(trimmed, segments);
  if (unparsable) raise(CommandClass.execute);

  for (final segment in segments) {
    final tokens = _tokenize(segment);
    if (_hasWriteRedirect(tokens)) raise(CommandClass.write);
    final words = tokens.where((t) => !_isRedirect(t)).toList();
    final analysis = windows ? _windowsSegment(words) : _unixSegment(words);
    raise(analysis.commandClass);
    sudo |= analysis.usesSudo;
    interactive ??= analysis.interactive;
  }

  return CommandVerdict(
    commandClass: result,
    usesSudo: sudo,
    interactive: interactive,
  );
}

String? _forbiddenReason(String command) {
  final c = command.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  for (final m in RegExp(r'\brm\s+([^|;&]*)').allMatches(c)) {
    final args = m.group(1)!.split(' ');
    final recursive = args.any(
        (a) => a == '--recursive' || RegExp(r'^-[a-z]*r[a-z]*$').hasMatch(a));
    const dangerous = {
      '/',
      '/*',
      '~',
      '~/',
      r'$home',
      r'$home/',
      '/home',
      '/etc',
      '/usr',
      '/var',
      '/boot',
      '/bin',
      '/lib'
    };
    if (recursive && args.any(dangerous.contains)) {
      return 'recursive delete of a system or home directory';
    }
  }
  final rules = <RegExp, String>{
    RegExp(r'--no-preserve-root'): 'recursive delete of the root directory',
    RegExp(r'\bmkfs(\.\w+)?\b'): 'formatting a filesystem',
    RegExp(r'\bdd\b[^|;&]*\bof=/dev/'): 'writing raw data to a device',
    RegExp(r'>\s*/dev/(sd|nvme|hd|vd|mmcblk)'): 'writing raw data to a device',
    RegExp(r'(^|[\s;&|])(shutdown|reboot|poweroff|halt)\b'):
        'shutting down or rebooting the server',
    RegExp(r'\binit\s+[06]\b'): 'shutting down or rebooting the server',
    RegExp(r'\bsystemctl\s+(poweroff|reboot|halt|kexec)\b'):
        'shutting down or rebooting the server',
    RegExp(r':\(\)\s*\{'): 'fork bomb',
    RegExp(r'\bchmod\b[^|;&]*-[a-z]*r[^|;&]*\s/(\s|$)'):
        'changing permissions of the whole filesystem',
    RegExp(r'\bchown\b[^|;&]*-[a-z]*r[^|;&]*\s/(\s|$)'):
        'changing ownership of the whole filesystem',
    RegExp(r'\bformat(\.com)?\s+[a-z]:'): 'formatting a drive',
    RegExp(r'\bstop-computer\b|\brestart-computer\b'):
        'shutting down or rebooting the server',
  };
  for (final entry in rules.entries) {
    if (entry.key.hasMatch(c)) return entry.value;
  }
  return null;
}

bool _splitSegments(String command, List<String> out) {
  var ok = true;
  final buffer = StringBuffer();
  var quote = '';
  for (var i = 0; i < command.length; i++) {
    final ch = command[i];
    if (quote.isNotEmpty) {
      if (ch == quote) quote = '';
      if (quote == '"' && ch == r'$' && _at(command, i + 1) == '(') {
        final inner = _readSubstitution(command, i + 2);
        if (inner == null) return false;
        out.add(inner.$1);
        i = inner.$2;
        buffer.write(' x ');
        continue;
      }
      if (quote == '"' && ch == '`') return false;
      buffer.write(ch);
      continue;
    }
    if (ch == "'" || ch == '"') {
      quote = ch;
      buffer.write(ch);
      continue;
    }
    if (ch == '`') return false;
    if (ch == r'$' && _at(command, i + 1) == '(') {
      final inner = _readSubstitution(command, i + 2);
      if (inner == null) return false;
      out.add(inner.$1);
      i = inner.$2;
      buffer.write(' x ');
      continue;
    }
    if (ch == ';' || ch == '\n' || ch == '|' || ch == '&') {
      final prev = _at(command, i - 1);
      final next = _at(command, i + 1);
      final isRedirectAmp = ch == '&' && (prev == '>' || next == '>');
      if (!isRedirectAmp) {
        _flush(buffer, out);
        if ((ch == '|' || ch == '&') && next == ch) i++;
        continue;
      }
    }
    buffer.write(ch);
  }
  if (quote.isNotEmpty) ok = false;
  _flush(buffer, out);
  return ok;
}

(String, int)? _readSubstitution(String s, int start) {
  var depth = 1;
  for (var i = start; i < s.length; i++) {
    if (s[i] == '(') depth++;
    if (s[i] == ')') {
      depth--;
      if (depth == 0) return (s.substring(start, i), i);
    }
  }
  return null;
}

String _at(String s, int i) => i >= 0 && i < s.length ? s[i] : '';

void _flush(StringBuffer buffer, List<String> out) {
  final text = buffer.toString().trim();
  if (text.isNotEmpty) out.add(text);
  buffer.clear();
}

List<String> _tokenize(String segment) {
  final tokens = <String>[];
  final buffer = StringBuffer();
  var quote = '';
  for (var i = 0; i < segment.length; i++) {
    final ch = segment[i];
    if (quote.isNotEmpty) {
      if (ch == quote) {
        quote = '';
      } else {
        buffer.write(ch);
      }
      continue;
    }
    if (ch == "'" || ch == '"') {
      quote = ch;
      continue;
    }
    if (ch == ' ' || ch == '\t') {
      if (buffer.isNotEmpty) tokens.add(buffer.toString());
      buffer.clear();
      continue;
    }
    if (ch == '>' || ch == '<') {
      final word = buffer.toString();
      final fdPrefix = RegExp(r'^\d*$').hasMatch(word) ? word : '';
      if (word.isNotEmpty && fdPrefix.isEmpty) tokens.add(word);
      buffer.clear();
      var op = '$fdPrefix$ch';
      while (i + 1 < segment.length &&
          (segment[i + 1] == '>' || segment[i + 1] == '&')) {
        op += segment[++i];
      }
      while (i + 1 < segment.length && segment[i + 1] == ' ') {
        i++;
      }
      final target = StringBuffer();
      while (i + 1 < segment.length && segment[i + 1] != ' ') {
        target.write(segment[++i]);
      }
      tokens.add('$op${target.toString()}');
      continue;
    }
    buffer.write(ch);
  }
  if (buffer.isNotEmpty) tokens.add(buffer.toString());
  return tokens;
}

bool _isRedirect(String token) => RegExp(r'^\d*[<>]').hasMatch(token);

bool _hasWriteRedirect(List<String> tokens) {
  for (final t in tokens) {
    final m = RegExp(r'^\d*(>>?|&>>?)&?(.*)$').firstMatch(t);
    if (m == null) continue;
    final target = m.group(2)!.toLowerCase();
    if (RegExp(r'^\d+$').hasMatch(target)) continue;
    if (target == '/dev/null' || target == 'nul' || target == r'$null') {
      continue;
    }
    return true;
  }
  return false;
}

class _Segment {
  const _Segment(this.commandClass, {this.usesSudo = false, this.interactive});

  final CommandClass commandClass;
  final bool usesSudo;
  final String? interactive;
}

const _unixRead = {
  'ls',
  'll',
  'dir',
  'cat',
  'head',
  'tail',
  'grep',
  'egrep',
  'fgrep',
  'rg',
  'stat',
  'file',
  'wc',
  'du',
  'df',
  'free',
  'ps',
  'pgrep',
  'uptime',
  'whoami',
  'id',
  'groups',
  'hostname',
  'uname',
  'date',
  'pwd',
  'echo',
  'printf',
  'which',
  'whereis',
  'type',
  'printenv',
  'lsblk',
  'lscpu',
  'lsusb',
  'lspci',
  'lsof',
  'ss',
  'netstat',
  'ping',
  'dig',
  'nslookup',
  'host',
  'journalctl',
  'tree',
  'sort',
  'uniq',
  'cut',
  'tr',
  'column',
  'jq',
  'basename',
  'dirname',
  'realpath',
  'readlink',
  'md5sum',
  'sha1sum',
  'sha256sum',
  'diff',
  'cmp',
  'last',
  'w',
  'who',
  'vmstat',
  'iostat',
  'mpstat',
  'nproc',
  'getconf',
  'cal',
  'tac',
  'nl',
  'od',
  'xxd',
  'strings',
  'zcat',
  'zgrep',
  'lsmod',
  'dmesg',
  'true',
  'false',
  'test',
  'seq',
  'sleep',
  'getent',
  'locale',
  'timedatectl',
  'hostnamectl',
  'awk',
  'sed',
  'find',
  'top',
  'ip',
  'systemctl',
  'docker',
  'git',
  'mount',
  'tar',
};

const _unixWrite = {
  'mkdir',
  'rmdir',
  'touch',
  'cp',
  'mv',
  'rm',
  'ln',
  'chmod',
  'chown',
  'chgrp',
  'tee',
  'truncate',
  'install',
  'unzip',
  'zip',
  'gzip',
  'gunzip',
  'bzip2',
  'xz',
  'split',
  'shred',
  'rsync',
  'scp',
  'mkfifo',
  'dd',
};

const _unixInteractive = {
  'vi',
  'vim',
  'nvim',
  'nano',
  'emacs',
  'pico',
  'less',
  'more',
  'htop',
  'btop',
  'atop',
  'watch',
  'ssh',
  'telnet',
  'ftp',
  'sftp',
  'mc',
  'tmux',
  'screen',
  'passwd',
  'su',
};

const _shells = {'bash', 'sh', 'zsh', 'dash', 'ksh', 'fish'};

_Segment _unixSegment(List<String> words) {
  var i = 0;
  var sudo = false;
  while (i < words.length) {
    final w = words[i];
    if (RegExp(r'^[A-Za-z_][A-Za-z0-9_]*=').hasMatch(w)) {
      i++;
      continue;
    }
    if (w == 'sudo' || w == 'doas') {
      sudo = true;
      i++;
      while (i < words.length && words[i].startsWith('-')) {
        final flag = words[i];
        i++;
        if ((flag == '-u' || flag == '-g') && i < words.length) i++;
      }
      continue;
    }
    if (w == 'command' || w == 'builtin' || w == 'exec' || w == 'nohup') {
      i++;
      continue;
    }
    break;
  }
  if (i >= words.length) {
    return _Segment(CommandClass.read, usesSudo: sudo);
  }
  final program = words[i].split('/').last;
  final args = words.sublist(i + 1);
  final cls = _unixProgramClass(program, args);

  String? interactive;
  if (_unixInteractive.contains(program)) {
    interactive = program;
  } else if (program == 'top' && !args.any((a) => a.contains('b'))) {
    interactive = 'top (use "top -b -n 1")';
  } else if (_shells.contains(program) && args.isEmpty) {
    interactive = program;
  }
  return _Segment(cls, usesSudo: sudo, interactive: interactive);
}

CommandClass _unixProgramClass(String program, List<String> args) {
  bool hasFlag(String pattern) => args.any((a) => RegExp(pattern).hasMatch(a));

  switch (program) {
    case 'find':
      if (args.any((a) =>
          a == '-exec' || a == '-execdir' || a == '-ok' || a == '-okdir')) {
        return CommandClass.execute;
      }
      if (args.any((a) => a == '-delete' || a == '-fprint' || a == '-fls')) {
        return CommandClass.write;
      }
      return CommandClass.read;
    case 'sed':
      if (hasFlag(r'^-[a-zA-Z]*i') || args.contains('--in-place')) {
        return CommandClass.write;
      }
      if (args.any((a) => RegExp(r'(^|;)\s*[ew]\s').hasMatch(a))) {
        return CommandClass.execute;
      }
      return CommandClass.read;
    case 'awk':
      if (args.any(
          (a) => a.contains('system') || a.contains('>') || a.contains('|'))) {
        return CommandClass.execute;
      }
      return CommandClass.read;
    case 'tar':
      final mode = args.isEmpty ? '' : args.first.replaceAll('-', '');
      if (RegExp(r'^[a-z]*t').hasMatch(mode) || args.contains('--list')) {
        return CommandClass.read;
      }
      return CommandClass.write;
    case 'ip':
      const changes = {
        'add',
        'del',
        'delete',
        'set',
        'flush',
        'change',
        'replace',
        'append'
      };
      return args.any(changes.contains)
          ? CommandClass.execute
          : CommandClass.read;
    case 'systemctl':
      const reads = {
        'status',
        'is-active',
        'is-enabled',
        'is-failed',
        'list-units',
        'list-unit-files',
        'list-timers',
        'show',
        'cat'
      };
      final sub = args.firstWhere((a) => !a.startsWith('-'), orElse: () => '');
      return reads.contains(sub) ? CommandClass.read : CommandClass.execute;
    case 'docker':
      const reads = {
        'ps',
        'images',
        'logs',
        'inspect',
        'stats',
        'version',
        'info',
        'top'
      };
      final sub = args.firstWhere((a) => !a.startsWith('-'), orElse: () => '');
      return reads.contains(sub) ? CommandClass.read : CommandClass.execute;
    case 'git':
      const reads = {
        'status',
        'log',
        'diff',
        'show',
        'branch',
        'remote',
        'rev-parse',
        'ls-files',
        'blame'
      };
      final sub = args.firstWhere((a) => !a.startsWith('-'), orElse: () => '');
      return reads.contains(sub) ? CommandClass.read : CommandClass.execute;
    case 'mount':
      return args.isEmpty ? CommandClass.read : CommandClass.execute;
    case 'date':
      return hasFlag(r'^-s|^--set') ? CommandClass.execute : CommandClass.read;
    case 'hostname':
      return args.any((a) => !a.startsWith('-'))
          ? CommandClass.execute
          : CommandClass.read;
    case 'top':
      return CommandClass.read;
  }
  if (_unixRead.contains(program)) return CommandClass.read;
  if (_unixWrite.contains(program)) return CommandClass.write;
  return CommandClass.execute;
}

const _psReadVerbs = {
  'get',
  'test',
  'select',
  'measure',
  'where',
  'sort',
  'format',
  'find',
  'resolve',
  'compare',
  'group',
  'convertto',
  'convertfrom',
  'out-string',
  'write-output',
  'write-host',
};

const _psWriteVerbs = {
  'new',
  'set',
  'add',
  'remove',
  'copy',
  'move',
  'rename',
  'clear',
  'out-file',
  'export',
  'expand',
  'compress',
};

const _cmdRead = {
  'dir',
  'type',
  'findstr',
  'find',
  'where',
  'whoami',
  'hostname',
  'systeminfo',
  'tasklist',
  'ipconfig',
  'echo',
  'ver',
  'tree',
  'more',
  'netstat',
  'ping',
  'nslookup',
  'set',
  'date',
  'time',
  'vol',
  'sort',
  'cd',
  'chdir',
  'ls',
  'cat',
  'gc',
  'gci',
  'gps',
  'pwd',
  'select',
  'measure',
  'where-object',
  'sort-object',
  'select-object',
  'format-table',
  'format-list',
};

const _cmdWrite = {
  'mkdir',
  'md',
  'copy',
  'xcopy',
  'robocopy',
  'move',
  'del',
  'erase',
  'rd',
  'rmdir',
  'ren',
  'rename',
  'attrib',
  'ni',
  'rm',
  'ri',
  'cp',
  'mv',
  'mi',
  'ci',
  'tee',
  'tee-object',
};

const _winInteractive = {
  'notepad',
  'edit',
  'vim',
  'nano',
  'ssh',
  'cmd',
  'powershell',
  'pwsh'
};

_Segment _windowsSegment(List<String> words) {
  if (words.isEmpty) return const _Segment(CommandClass.read);
  final program = words.first.toLowerCase().replaceAll(RegExp(r'\.exe$'), '');
  final args = words.sublist(1);

  if (program == 'powershell' || program == 'pwsh' || program == 'cmd') {
    final commandIndex = args.indexWhere((a) {
      final l = a.toLowerCase();
      return l == '-command' || l == '-c' || l == '/c' || l == '/k';
    });
    if (commandIndex >= 0 && commandIndex + 1 < args.length) {
      final inner = args.sublist(commandIndex + 1).join(' ');
      final verdict = classifyCommand(inner, windows: true);
      return _Segment(verdict.commandClass, interactive: verdict.interactive);
    }
    return _Segment(CommandClass.execute, interactive: program);
  }

  if (_winInteractive.contains(program)) {
    return _Segment(CommandClass.execute, interactive: program);
  }
  if (_cmdRead.contains(program)) return const _Segment(CommandClass.read);
  if (_cmdWrite.contains(program)) return const _Segment(CommandClass.write);

  final dash = program.indexOf('-');
  if (dash > 0) {
    final verb = program.substring(0, dash);
    if (_psReadVerbs.contains(verb) || _psReadVerbs.contains(program)) {
      return const _Segment(CommandClass.read);
    }
    if (_psWriteVerbs.contains(verb) || _psWriteVerbs.contains(program)) {
      return const _Segment(CommandClass.write);
    }
  }
  return const _Segment(CommandClass.execute);
}
