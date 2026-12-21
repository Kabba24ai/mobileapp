<?php

/**
 * Rent 'n King privacy policy: add the KABBA.AI mobile app section (owner ticket only).
 *
 * Owner's instruction, 2026-12-20: "Update the Rent 'n King privacy policy with the
 * proposed mobile application section." The App Store lists
 * https://rentnking.com/privacy-policy as KABBA.AI's privacy policy.
 *
 * Run by the engineering gateway under an owner ticket, as the installation's account:
 *
 *   php add-app-section-to-privacy-policy.php --root=/home/rentnking/public_html \
 *       --expect-database=rentnking_kabba2 --mode=check
 *   php add-app-section-to-privacy-policy.php --root=... --expect-database=rentnking_kabba2 \
 *       --mode=apply --confirm=UPDATE
 *
 * What it does, and nothing else:
 *  - refuses unless the installation's database is the one named (no other customer's site);
 *  - reads the one setting Kabba admin > Configurations > Privacy Policy edits
 *    (settings: 'Privacy Policy Settings' / privacy_policy_description);
 *  - makes three changes, each only if its anchor occurs exactly once:
 *      1. "Last Updated" becomes today's date (America/Chicago);
 *      2. the introduction gains one sentence pointing to section 11;
 *      3. section 11 (the app) goes in just before the closing "By using our website" line;
 *  - cleans the result exactly as the admin Save button does (PurifyHelper);
 *  - in apply mode, writes that one value the way the admin Save button does, then reads
 *    it back, and prints the previous value in full as the backup.
 *
 * Every other word of the policy, every other setting and every other installation stay as
 * they are. If section 11 is already there it changes nothing.
 */

use App\Helpers\PurifyHelper;
use App\Models\Configurations\Setting;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

const SETTING_TYPE = 'Privacy Policy Settings';
const SETTING_NAME = 'privacy_policy_description';

const INTRO_ANCHOR = 'your choices regarding the collection and use of your data.</p>';
const INTRO_NEW = 'your choices regarding the collection and use of your data. This Privacy Policy covers our website and the KABBA.AI mobile app, which section 11 describes.</p>';
const CLOSING_ANCHOR = '<p>By using our website, you agree to terms outlined in this Privacy Policy.</p>';
const LAST_UPDATED = '~(<strong>Last Updated:</strong>(?:<span>[^<]*</span>|\s|&nbsp;|\x{00A0})*)([A-Z][a-z]+ \d{1,2}, \d{4})~u';
const ALREADY_THERE = 'KABBA.AI';

const SECTION_11 = <<<'HTML'
<h3>11. Our Mobile App (KABBA.AI)</h3>
<p>11.1 <strong>Who Uses the App:</strong> KABBA.AI is the mobile app of the Kabba rental management system. It is intended for the authorized personnel of Rent 'n King and of other equipment rental companies that use Kabba, who use it for deliveries and returns of rental equipment, equipment inspections and rental orders. It is not directed to children. This section applies to the app whichever of these rental companies uses it.</p>
<p>11.2 <strong>Information Collected Through the App:</strong> Employees enter or capture the following in the app:</p>
<ul>
<li>Customer names, email addresses, phone numbers and addresses</li>
<li>Rental orders, including the products, rental dates and prices</li>
<li>Payment card details entered to pay for an order, which are sent to the rental company's payment processor</li>
<li>Photos and videos, with sound, of equipment, deliveries, returns, damage and parts</li>
<li>Photos of driver's licenses and their expiration dates</li>
<li>Signatures, checklist answers and notes</li>
</ul>
<p>The app also collects the employee's account and information about the device: its model, operating system and app version, an identifier for the app installation, and the address used to send it notifications.</p>
<p>11.3 <strong>How It Is Used:</strong> The rental company uses this information to provide and document its rentals, deliveries and returns, the condition of its equipment and any damage, and its billing, and to send work notifications to its employees. Each rental company's information is kept in its own Kabba system and is not shared with other rental companies.</p>
<p>11.4 <strong>Service Providers:</strong> The app uses Google Firebase, a service of Google LLC, to deliver notifications, to measure how the app is used (Google Analytics for Firebase) and to report app crashes (Firebase Crashlytics). Firebase receives device and app installation identifiers, the device model, operating system and app version, an approximate location derived from the device's network (IP) address, information about how the app is used, and crash reports. Card payments are processed by the rental company's payment processor. We share information with service providers only so that they can provide their services, and they must protect it as this policy does: Google provides Firebase and Google Analytics under its data processing terms, and the app's Analytics data is not shared with Google for its other products or for advertising; payment processors must protect card details under the Payment Card Industry Data Security Standard (PCI DSS).</p>
<p>11.5 <strong>No Advertising or Tracking:</strong> The app shows no advertising. Information collected through the app is not used for advertising, and the app does not track anyone across other companies' apps or websites.</p>
<p>11.6 <strong>How Long Information Is Kept:</strong> Each rental company keeps this information as part of its rental and business records for as long as it considers necessary for the purposes described above, including documenting the condition of its equipment and resolving claims and disputes, or as required by law. Some photos and videos are removed sooner, automatically or under the company's settings. Google keeps the information Firebase receives for the periods that apply to these Google services.</p>
<p>11.7 <strong>Questions and Requests:</strong> If you rent from Rent 'n King, you can ask us what personal information we hold about you, or ask us to correct or delete it, by calling <a href="tel:6158156734">(615) 815-6734</a>. If you rent from another rental company that uses Kabba, please contact that company, which is responsible for the information about its own customers; you can also contact us and we will pass your request to that company. Employees who use the app can contact their employer. We may keep information that we need for accounting, tax, insurance or legal purposes or to resolve claims and disputes, or that the law requires us to keep.</p>
<p>11.8 <strong>Withdrawing Consent:</strong> You can withdraw the permissions you gave the app, such as access to the camera, microphone, photos, calendar and notifications, at any time in your iPhone's Settings. The app then cannot do the work that needs them, such as the photos and videos a delivery or return requires. Analytics and crash reports are collected only when the app runs, and stop when you delete the app. Customers can opt out of marketing communications as described in section 6. Withdrawing consent does not remove information already collected; to ask for that, see 11.7.</p>
HTML;

/** Plain-text fragments the cleaned result must still contain, or nothing is written. */
const MUST_SURVIVE = [
    '11. Our Mobile App (KABBA.AI)', '11.1', '11.2', '11.3', '11.4', '11.5', '11.6', '11.7', '11.8',
    'Google Firebase', 'No Advertising or Tracking', 'tel:6158156734', 'which section 11 describes',
    '1.1 Development 360, Inc', '10. Contact Us',
];

function out(string $line): void
{
    fwrite(STDOUT, $line . "\n");
}

function refuse(string $why): never
{
    out("REFUSED: {$why}");
    out('Nothing was written.');
    exit(2);
}

$options = ['root' => null, 'expect-database' => null, 'mode' => null, 'confirm' => null];
foreach (array_slice($argv, 1) as $arg) {
    if (! preg_match('/^--([a-z-]+)=(.*)$/', $arg, $m) || ! array_key_exists($m[1], $options)) {
        refuse("unknown argument {$arg}");
    }
    $options[$m[1]] = $m[2];
}
$root = rtrim((string) $options['root'], '/');
if ($root === '' || ! is_file($root . '/artisan') || ! is_file($root . '/bootstrap/app.php')) {
    refuse('--root must be a Kabba installation');
}
if (! in_array($options['mode'], ['check', 'apply'], true)) {
    refuse('--mode must be check or apply');
}
if ($options['mode'] === 'apply' && $options['confirm'] !== 'UPDATE') {
    refuse('apply needs --confirm=UPDATE');
}
if ((string) $options['expect-database'] === '') {
    refuse('--expect-database is required');
}

require $root . '/vendor/autoload.php';
$app = require $root . '/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

$database = DB::connection()->getDatabaseName();
out("installation={$root}");
out("database={$database}");
out('app_url=' . config('app.url'));
if ($database !== $options['expect-database']) {
    refuse("this installation's database is {$database}, not {$options['expect-database']}");
}

$rows = DB::table('settings')->where('setting_type', SETTING_TYPE)->where('setting_name', SETTING_NAME)
    ->get(['id', 'setting_value', 'is_encrypted', 'updated_at']);
if ($rows->count() !== 1) {
    refuse('expected exactly one privacy policy text, found ' . $rows->count());
}
$row = $rows->first();
if ((int) $row->is_encrypted !== 0) {
    refuse('the privacy policy text is marked encrypted');
}
$old = (string) $row->setting_value;
$oldHash = hash('sha256', $old);
out("setting_id={$row->id} last_saved={$row->updated_at}");
out('current_length=' . strlen($old) . " current_sha256={$oldHash}");

if (str_contains($old, ALREADY_THERE)) {
    out('ALREADY PRESENT: the policy already mentions KABBA.AI. Nothing was written.');
    exit(0);
}

foreach (['introduction' => INTRO_ANCHOR, 'closing line' => CLOSING_ANCHOR] as $label => $anchor) {
    $count = substr_count($old, $anchor);
    if ($count !== 1) {
        refuse("the {$label} anchor occurs {$count} times, expected once");
    }
}
$dateMatches = preg_match_all(LAST_UPDATED, $old);
if ($dateMatches !== 1) {
    refuse("the Last Updated date occurs {$dateMatches} times, expected once");
}

$today = Carbon::now('America/Chicago')->format('F j, Y');
$new = preg_replace(LAST_UPDATED, '${1}' . $today, $old, 1);
$new = str_replace(INTRO_ANCHOR, INTRO_NEW, $new);
$new = str_replace(CLOSING_ANCHOR, SECTION_11 . "\n" . CLOSING_ANCHOR, $new);

// Exactly what the admin Save button stores (SaveRequest::prepareForValidation).
$cleaned = PurifyHelper::purify(['privacy' => [SETTING_NAME => $new]])['privacy'][SETTING_NAME];
if (! is_string($cleaned) || $cleaned === '') {
    refuse('the cleaned text is empty');
}
foreach (MUST_SURVIVE as $fragment) {
    if (! str_contains($cleaned, $fragment)) {
        refuse("the cleaned text lost \"{$fragment}\"");
    }
}
$newHash = hash('sha256', $cleaned);
out("last_updated_becomes={$today}");
out('new_length=' . strlen($cleaned) . " new_sha256={$newHash}");

if ($options['mode'] === 'check') {
    out('CHECK OK: all three anchors found once; nothing was written.');
    out('--- section 11 as it will be stored ---');
    $start = strpos($cleaned, '<h3>11.');
    out($start === false ? '(not found)' : substr($cleaned, $start, strpos($cleaned, CLOSING_ANCHOR) - $start));
    exit(0);
}

DB::transaction(function () use ($row, $oldHash, $cleaned) {
    $current = DB::table('settings')->where('id', $row->id)->lockForUpdate()->value('setting_value');
    if (hash('sha256', (string) $current) !== $oldHash) {
        refuse('the policy changed while this ran');
    }
    // Same statement as Admin\Configurations\PrivacyPolicy\SaveController.
    Setting::where('setting_name', SETTING_NAME)->where('setting_type', SETTING_TYPE)
        ->update(['setting_value' => $cleaned]);
});

$stored = (string) DB::table('settings')->where('id', $row->id)->value('setting_value');
if (hash('sha256', $stored) !== $newHash) {
    out('WARNING: the stored text differs from what was written; sha256=' . hash('sha256', $stored));
    exit(1);
}
out("UPDATED: stored sha256={$newHash}");
out('--- previous text (backup), between the markers ---');
out('<<<PREVIOUS_PRIVACY_POLICY');
out($old);
out('PREVIOUS_PRIVACY_POLICY>>>');
exit(0);
