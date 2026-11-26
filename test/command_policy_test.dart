import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/ai/command_policy.dart';

CommandClass cls(String c, {bool windows = false}) =>
    classifyCommand(c, windows: windows).commandClass;

void main() {
  group('linux read', () {
    for (final c in [
      'ls -la /var/log',
      'cat /etc/os-release',
      'df -h',
      'free -m',
      'ps aux --sort=-%cpu | head -n 10',
      'top -b -n 1 | head -20',
      'du -sh * 2>/dev/null | sort -h',
      'grep -r "error" /var/log/syslog | tail -5',
      'find /var/log -name "*.log" -mtime -1',
      'systemctl status nginx',
      'docker ps',
      'journalctl -u ssh --no-pager -n 50',
      'echo hello 2>&1',
      'sed -n 1,10p file.txt',
      'awk \'{print \$1}\' access.log',
      'tar -tzf backup.tar.gz',
      'ip addr',
      'uptime && whoami',
    ]) {
      test(c, () => expect(cls(c), CommandClass.read));
    }
  });

  group('linux write', () {
    for (final c in [
      'mkdir -p backup',
      'touch notes.txt',
      'cp a.txt b.txt',
      'rm old.log',
      'echo hi > file.txt',
      'echo hi >> file.txt',
      'ls > listing.txt',
      'cat a | tee b',
      'sed -i s/a/b/ config.ini',
      'find . -name "*.tmp" -delete',
      'tar -czf backup.tar.gz dir',
      'ls; mkdir x',
      'ls && touch y',
    ]) {
      test(c, () => expect(cls(c), CommandClass.write));
    }
  });

  group('linux execute', () {
    for (final c in [
      'systemctl restart nginx',
      'apt install htop',
      'kill 1234',
      './deploy.sh',
      'python3 script.py',
      'bash -c "ls"',
      'docker run hello-world',
      'find . -exec rm {} \\;',
      'curl https://example.com',
      'ls | xargs rm',
      'echo `whoami`',
      'git pull',
      'some-unknown-tool --flag',
      'awk \'{system("rm x")}\' f',
      'ls "unterminated',
    ]) {
      test(c, () => expect(cls(c), CommandClass.execute));
    }
  });

  test('command substitution is classified by its content', () {
    expect(cls('echo \$(date)'), CommandClass.read);
    expect(cls('echo "today: \$(mkdir d)"'), CommandClass.write);
    expect(cls('echo \$(rm -r x)'), CommandClass.write);
    expect(cls('echo \$(systemctl restart nginx)'), CommandClass.execute);
  });

  test('sudo is detected but the program still decides the class', () {
    final v = classifyCommand('sudo -u www-data ls /srv');
    expect(v.usesSudo, isTrue);
    expect(v.commandClass, CommandClass.read);
    expect(classifyCommand('ls').usesSudo, isFalse);
  });

  test('quoted separators are not treated as command separators', () {
    expect(cls('echo "a; rm -r x"'), CommandClass.read);
    expect(cls("grep 'a|b' file"), CommandClass.read);
  });

  group('always forbidden', () {
    for (final c in [
      'rm -rf /',
      'rm -fr /*',
      'sudo rm -r -f ~',
      'rm -rf --no-preserve-root /',
      'mkfs.ext4 /dev/sda1',
      'dd if=/dev/zero of=/dev/sda',
      'shutdown -h now',
      'sudo reboot',
      'ls; poweroff',
      'init 0',
      'systemctl reboot',
      ':(){ :|:& };:',
      'chmod -R 777 /',
    ]) {
      test(c, () => expect(classifyCommand(c).forbidden, isNotNull));
    }

    test('ordinary deletes are not forbidden', () {
      expect(classifyCommand('rm -rf ./build').forbidden, isNull);
      expect(classifyCommand('rm -r /tmp/cache').forbidden, isNull);
    });
  });

  group('interactive programs are flagged', () {
    for (final c in [
      'vim file',
      'top',
      'htop',
      'less log.txt',
      'ssh host',
      'bash'
    ]) {
      test(c, () => expect(classifyCommand(c).interactive, isNotNull));
    }
    test('batch top is fine', () {
      expect(classifyCommand('top -b -n 1').interactive, isNull);
    });
  });

  group('windows', () {
    test('cmd and powershell reads', () {
      expect(cls('dir C:\\Users', windows: true), CommandClass.read);
      expect(cls('tasklist', windows: true), CommandClass.read);
      expect(
          cls('powershell -NoProfile -Command "Get-Process | Sort-Object CPU"',
              windows: true),
          CommandClass.read);
    });
    test('writes', () {
      expect(cls('mkdir backup', windows: true), CommandClass.write);
      expect(cls('del old.log', windows: true), CommandClass.write);
      expect(
          cls('powershell -Command "New-Item -ItemType Directory x"',
              windows: true),
          CommandClass.write);
      expect(cls('echo hi > a.txt', windows: true), CommandClass.write);
    });
    test('executes and forbidden', () {
      expect(cls('taskkill /PID 12', windows: true), CommandClass.execute);
      expect(
          cls('powershell -Command "Restart-Service spooler"', windows: true),
          CommandClass.execute);
      expect(
          classifyCommand('powershell -Command "Stop-Computer"', windows: true)
              .forbidden,
          isNotNull);
      expect(classifyCommand('format C:', windows: true).forbidden, isNotNull);
    });
  });
}
