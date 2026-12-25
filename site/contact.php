<?php
declare(strict_types=1);

const STORAGE = __DIR__ . '/storage';

function finish(bool $ok, string $message, int $code = 200): never
{
    http_response_code($code);
    header('X-Content-Type-Options: nosniff');

    if (str_contains($_SERVER['HTTP_ACCEPT'] ?? '', 'application/json')) {
        header('Content-Type: application/json; charset=utf-8');
        exit(json_encode(['ok' => $ok, 'message' => $message]));
    }

    header('Content-Type: text/html; charset=utf-8');
    exit('<!DOCTYPE html><meta name="viewport" content="width=device-width"><title>Addison Tech</title><p>'
        . htmlspecialchars($message) . '</p><p><a href="./">Back to the site</a></p>');
}

function field(string $name, int $max): string
{
    $value = $_POST[$name] ?? '';
    $value = is_string($value) ? trim($value) : '';

    return mb_substr($value, 0, $max);
}

// five messages an hour from one address, so nobody can flood the inbox
function tooMany(string $ip): bool
{
    $file = fopen(STORAGE . '/limits.json', 'c+');
    if (!$file || !flock($file, LOCK_EX)) {
        return false;
    }

    $since = time() - 3600;
    $all = json_decode(stream_get_contents($file) ?: '[]', true) ?: [];
    foreach ($all as $key => $times) {
        $all[$key] = array_values(array_filter($times, fn ($time) => $time > $since));
        if (!$all[$key]) {
            unset($all[$key]);
        }
    }

    $key = hash('sha256', $ip);
    $blocked = count($all[$key] ?? []) >= 5;
    if (!$blocked) {
        $all[$key][] = time();
    }

    ftruncate($file, 0);
    rewind($file);
    fwrite($file, json_encode($all));
    fclose($file);

    return $blocked;
}

function sendMail(array $config, string $subject, string $body, ?string $replyTo): bool
{
    $user = $config['smtp_user'];
    $server = @stream_socket_client(
        'ssl://' . $config['smtp_host'] . ':' . (int) ($config['smtp_port'] ?? 465),
        $errorCode,
        $error,
        15
    );
    if (!$server) {
        error_log('Contact form: could not reach the mail server. ' . $error);
        return false;
    }
    stream_set_timeout($server, 15);

    $say = function (?string $line, int $expected) use ($server): bool {
        if ($line !== null) {
            fwrite($server, $line . "\r\n");
        }
        do {
            $reply = fgets($server, 600);
        } while ($reply !== false && ($reply[3] ?? ' ') === '-');

        return $reply !== false && (int) $reply === $expected;
    };

    $headers = [
        'Date: ' . date('r'),
        'From: Addison Tech website <' . $user . '>',
        'To: <' . $config['to'] . '>',
        'Subject: =?UTF-8?B?' . base64_encode($subject) . '?=',
        'Message-ID: <' . bin2hex(random_bytes(12)) . '@addisontech>',
        'MIME-Version: 1.0',
        'Content-Type: text/plain; charset=utf-8',
        'Content-Transfer-Encoding: base64',
    ];
    if ($replyTo) {
        $headers[] = 'Reply-To: <' . $replyTo . '>';
    }
    $mail = implode("\r\n", $headers) . "\r\n\r\n" . chunk_split(base64_encode($body)) . '.';

    $sent = $say(null, 220)
        && $say('EHLO addisontech.xo.je', 250)
        && $say('AUTH LOGIN', 334)
        && $say(base64_encode($user), 334)
        && $say(base64_encode($config['smtp_pass']), 235)
        && $say('MAIL FROM:<' . $user . '>', 250)
        && $say('RCPT TO:<' . $config['to'] . '>', 250)
        && $say('DATA', 354)
        && $say($mail, 250);

    fwrite($server, "QUIT\r\n");
    fclose($server);
    if (!$sent) {
        error_log('Contact form: the mail server refused the message.');
    }

    return $sent;
}

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    header('Allow: POST');
    finish(false, 'Please use the contact form.', 405);
}

$origin = $_SERVER['HTTP_ORIGIN'] ?? '';
if ($origin !== '' && preg_replace('#^https?://#', '', $origin) !== ($_SERVER['HTTP_HOST'] ?? '')) {
    finish(false, 'Please send your message from the contact form.', 403);
}

if (field('website', 200) !== '') {
    finish(true, 'Thank you. Your message has been sent.');
}

$name = preg_replace('/[\r\n]+/', ' ', field('name', 80));
$reach = preg_replace('/[\r\n]+/', ' ', field('reach', 120));
$message = field('message', 3000);
$isEmail = filter_var($reach, FILTER_VALIDATE_EMAIL) !== false;
$isPhone = preg_match('/^\+?[\d\s()-]{7,20}$/', $reach) === 1;

if ($name === '' || $message === '') {
    finish(false, 'Please fill in your name and message.', 422);
}
if (!$isEmail && !$isPhone) {
    finish(false, 'Please check your email or phone number.', 422);
}
if (tooMany($_SERVER['REMOTE_ADDR'] ?? '')) {
    finish(false, 'You have sent several messages. Please use WhatsApp, or try again in an hour.', 429);
}

$saved = file_put_contents(
    STORAGE . '/messages.jsonl',
    json_encode(['at' => date('c'), 'name' => $name, 'reach' => $reach, 'message' => $message], JSON_UNESCAPED_UNICODE) . "\n",
    FILE_APPEND | LOCK_EX
) !== false;

$config = is_file(__DIR__ . '/config.php') ? (array) require __DIR__ . '/config.php' : [];
$ready = !empty($config['to']) && !empty($config['smtp_host']) && !empty($config['smtp_user']) && !empty($config['smtp_pass']);
$sent = $ready && sendMail(
    $config,
    'Website message from ' . $name,
    "Name: $name\nReach them at: $reach\n\n$message\n",
    $isEmail ? $reach : null
);

if (!$saved && !$sent) {
    finish(false, 'Your message was not sent. Please use WhatsApp instead.', 500);
}

finish(true, 'Thank you. Your message has been sent.');
