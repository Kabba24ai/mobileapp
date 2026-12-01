<?php
// Staging-only seed for PriorityMaintenance1032UITests (mobile 1.0.32, 2026-12-01). NEVER run against production.
//
//   PM_BASE=10320 APP_TIMEZONE=America/Chicago APP_ENV=testing DB_DATABASE=<staging> \
//     php artisan tinker --execute="require '<path>/PriorityMaintenance1032StagingSeed.php';"
//
// APP_TIMEZONE must be the shop's: "today" is the installation's calendar date.
//
// Account (password pm1032-pass-123): driver@pm1032.local — a driver, so Dispatch lists the stops.
//
// Pickup notes (Task 1): three RETURNS for today assigned to the driver (delivery completed):
//   BASE+1  "Paula Pickup"      two notes: a multi-paragraph office note with special characters
//                                (gate code, "do not drive" areas) and the customer's checkout note
//   BASE+2  "Ned Nonotes"       no notes at all
//   BASE+3  "Clara Combined"    one short note — and a SECOND order for another customer (BASE+4,
//                                "Otto Other") whose note must never appear on Clara's pickup
// One DELIVERY for today (BASE+5, "Della Delivery") with a note — the delivery side still shows it.
//
// Queue Line (Task 3 + Task 2): Rental lines not yet delivered, across two stores, by calendar day:
//   overdue (yesterday), today, tomorrow, +3 days, +10 days — Truck and In-Store — each with a unit
//   assigned. (+3 days stands for "after tomorrow", e.g. Monday's work seen on a Friday: the phone does
//   no date arithmetic, Laravel applies the window; the Friday/Saturday clock walk-through is the
//   backend test test_friday_and_saturday_crews_see_and_stage_mondays_rentals_with_all.) One line has no Product Options (Assembly Review shows "No Product Options Selected").
// Each order also carries a Billing dashboard note that must NOT appear anywhere a driver looks.
// Nothing here is a real customer.

use App\Models\ChecklistManagement\ChecklistMaster\ChecklistMaster;
use App\Models\ChecklistManagement\CustomerAdmin\CustomerAdminCategory;
use App\Models\ChecklistManagement\CustomerAdmin\CustomerAdminQuestion;
use App\Models\ChecklistManagement\CustomerAdmin\CustomerAdminQuestionAnswer;
use App\Models\ChecklistManagement\CustomerAdmin\CustomerAdminTemplate;
use App\Models\ChecklistManagement\CustomerAdmin\CustomerAdminTemplateQuestion;
use App\Models\Customers\Customer;
use App\Models\Iam\Personnel\User;
use App\Models\MaintenanceManagement\Equipment;
use App\Models\MaintenanceManagement\EquipmentSoftAssign;
use App\Models\Orders\Order;
use App\Models\Orders\OrderAddress;
use App\Models\Orders\OrderProduct;
use App\Models\ProductManagement\Product;
use App\Models\Stores\Store;
use Illuminate\Support\Facades\DB;

if (app()->environment('production')) { echo "REFUSED: production\n"; return; }

$base = (int) (getenv('PM_BASE') ?: 10320);
if (Order::where('order_number', (string) ($base + 1))->exists()) { echo "ALREADY SEEDED for base {$base}\n"; return; }

$pickupNote = "Gate code #4471 — use the SIDE gate (left of the mailbox), not the front drive.\n\n"
    . "Do NOT drive across the septic field & leach lines east of the barn; the lawn is soft after rain.\n\n"
    . "- Excavator is parked behind the blue container\n- Keys in the lockbox (code 0912)\n- \"Beware of dog\": call 20 minutes before arriving\n\n"
    . "Trailers park at the road; the driveway is a 15% grade.";

$driver = User::where('email', 'driver@pm1032.local')->first() ?? User::create([
    'first_name' => 'Dana', 'last_name' => 'Driver', 'email' => 'driver@pm1032.local', 'status' => 'Active',
    'password' => bcrypt('pm1032-pass-123'),
]);
User::whereKey($driver->id)->update(['is_driver' => true]);
$office = User::where('email', 'office@pm1032.local')->first() ?? User::create([
    'first_name' => 'Amber', 'last_name' => 'Office', 'email' => 'office@pm1032.local', 'status' => 'Active',
    'password' => bcrypt('pm1032-pass-123'),
]);

$made = DB::transaction(function () use ($base, $driver, $office, $pickupNote) {
    $north = Store::where('store_name', 'PM North Yard')->first() ?? Store::create(['store_name' => 'PM North Yard', 'status' => 'Active']);
    $south = Store::where('store_name', 'PM South Yard')->first() ?? Store::create(['store_name' => 'PM South Yard', 'status' => 'Active']);

    $category = CustomerAdminCategory::create(['category_name' => "PM Condition {$base}"]);
    $q = CustomerAdminQuestion::create(['question_name' => "PM body damage {$base}", 'category_id' => $category->id,
        'question_delivery_text' => 'Any body damage at delivery?', 'question_return_text' => 'Any body damage at return?', 'required_question' => true]);
    CustomerAdminQuestionAnswer::create(['answer_delivery_text' => 'No damage', 'answer_return_text' => 'No damage', 'question_id' => $q->id, 'index_number' => 1]);
    $template = CustomerAdminTemplate::create(['template_name' => "PM Checklist {$base}", 'active_template' => true]);
    CustomerAdminTemplateQuestion::create(['template_id' => $template->id, 'question_id' => $q->id, 'index_number' => 1]);
    $master = ChecklistMaster::create(['checklist_system_name' => "PM Master {$base}", 'customer_admin_template_id' => $template->id]);

    $today = now()->format('Y-m-d');
    $made = [];

    $makeOrder = function (int $number, string $first, string $last) {
        $customer = Customer::create(['first_name' => $first, 'last_name' => $last, 'email' => "pm1032-{$number}@test.local"]);
        $order = Order::create(['order_number' => (string) $number, 'order_date' => now()->subDays(3)->format('Y-m-d'),
            'customer_name' => "{$first} {$last}", 'customer_id' => $customer->id, 'grand_total' => 200]);
        OrderAddress::create(['order_id' => $order->id, 'type' => 'Shipping', 'first_name' => $first, 'last_name' => $last,
            'address' => '1200 Test Ridge Rd', 'city' => 'Knoxville', 'state' => 'TN', 'zip_code' => '37919']);
        return [$order, $customer];
    };
    $makeUnit = function (string $tag, Product $product, Store $store) use ($master) {
        return Equipment::create(['equipment_name' => 'PM Unit', 'equipment_id' => $tag, 'brand' => 'Bobcat',
            'current_status' => 'available', 'checklist_master_id' => $master->id, 'power_source_type' => null,
            'hour_tracking' => 'No', 'store_id' => $store->id, 'assigned_product_id' => $product->id]);
    };
    $notes = function (Order $order, Customer $customer, ?string $officeNote, ?string $customerNote) use ($office) {
        if ($customerNote) {
            $n = $order->notes()->create(['note' => $customerNote, 'created_by_type' => Customer::class, 'created_by_id' => $customer->id]);
            DB::table('order_notes')->where('id', $n->id)->update(['created_at' => now()->subDay(), 'updated_at' => now()->subDay()]);
        }
        if ($officeNote) {
            $order->notes()->create(['note' => $officeNote, 'user_id' => $office->id, 'created_by_type' => User::class, 'created_by_id' => $office->id]);
        }
        $order->notes()->create(['note' => 'BILLING ONLY: promised to pay Friday.', 'note_type' => 'dashboard', 'user_id' => $office->id,
            'created_by_type' => User::class, 'created_by_id' => $office->id]);
    };

    // ── Task 1: returns (pickups) for today, assigned to the driver, delivery completed ──
    $pickups = [
        $base + 1 => ['Paula', 'Pickup', $pickupNote, 'Please latch the pasture gate behind you — horses loose.'],
        $base + 2 => ['Ned', 'Nonotes', null, null],
        $base + 3 => ['Clara', 'Combined', 'Leave the gate open; the owner is on site until noon.', null],
    ];
    foreach ($pickups as $number => [$first, $last, $officeNote, $customerNote]) {
        [$order, $customer] = $makeOrder($number, $first, $last);
        $product = Product::create(['product_name' => 'PM Excavator', 'slug' => "pm-pickup-{$number}-" . uniqid(), 'product_type' => 'Rental']);
        $line = OrderProduct::create(['order_id' => $order->id, 'product_id' => $product->id, 'product_name' => 'PM Excavator',
            'price' => 100, 'quantity' => 1, 'total' => 100,
            'delivery_date' => now()->subDays(2)->format('Y-m-d'), 'pickup_date' => $today, 'pickup_time' => '10:00',
            'delivery_status' => 'Completed', 'is_delivered' => true, 'pickup_status' => 'Pending',
            'delivery_transport_mode' => 'Truck', 'pickup_transport_mode' => 'Truck',
            'delivery_store_id' => $north->id, 'pickup_store_id' => $north->id, 'hour_tracking' => 'No',
            'delivery_by' => $driver->id, 'pickup_by' => $driver->id,
            'product_data' => ['product_type' => 'Rental', 'product_variant' => 'daily', 'product_rental_items_prices' => [], 'product_option_items' => []]]);
        $unit = $makeUnit("PMR{$number}", $product, $north);
        EquipmentSoftAssign::create(['equipment_id' => $unit->id, 'order_id' => $order->id, 'order_product_id' => $line->id, 'assigned_by' => $driver->id]);
        $notes($order, $customer, $officeNote, $customerNote);
        $made[] = "pickup {$number} uid={$order->unique_id} customer=\"{$first} {$last}\" line={$line->unique_id}";
    }
    // Another customer's order with its own note — never shown on Clara's pickup.
    [$otherOrder, $otherCustomer] = $makeOrder($base + 4, 'Otto', 'Other');
    $notes($otherOrder, $otherCustomer, "OTHER CUSTOMER ONLY: code 1111 at the east gate.", null);
    $made[] = "other order " . ($base + 4) . " uid={$otherOrder->unique_id}";

    // ── Delivery for today with a note (the delivery side still shows instructions) ──
    [$order, $customer] = $makeOrder($base + 5, 'Della', 'Delivery');
    $product = Product::create(['product_name' => 'PM Skid Steer', 'slug' => "pm-delivery-" . uniqid(), 'product_type' => 'Rental']);
    $line = OrderProduct::create(['order_id' => $order->id, 'product_id' => $product->id, 'product_name' => 'PM Skid Steer',
        'price' => 100, 'quantity' => 1, 'total' => 100, 'delivery_date' => $today, 'delivery_time' => '08:00',
        'delivery_status' => 'Pending', 'pickup_status' => 'Pending', 'delivery_transport_mode' => 'Truck', 'pickup_transport_mode' => 'Truck',
        'delivery_store_id' => $north->id, 'pickup_store_id' => $north->id, 'hour_tracking' => 'No', 'delivery_by' => $driver->id,
        'product_data' => ['product_type' => 'Rental', 'product_variant' => 'daily', 'product_rental_items_prices' => [], 'product_option_items' => []]]);
    $unit = $makeUnit('PMD' . ($base + 5), $product, $north);
    EquipmentSoftAssign::create(['equipment_id' => $unit->id, 'order_id' => $order->id, 'order_product_id' => $line->id, 'assigned_by' => $driver->id]);
    $notes($order, $customer, 'Delivery: set the skid steer on the gravel pad by the shed.', null);
    $made[] = "delivery " . ($base + 5) . " uid={$order->unique_id} customer=\"Della Delivery\" line={$line->unique_id}";

    // ── Task 3: Queue Line work across the calendar, two stores, Truck and In-Store ──
    $queue = [
        [6,  'Quinn',  'Overdue',  -1, $north, 'Truck'],
        [7,  'Tess',   'Today',     0, $north, 'Truck'],
        [8,  'Sam',    'Storetoday',0, $south, 'Store'],
        [9,  'Tom',    'Tomorrow',  1, $south, 'Truck'],
        [10, 'Ada',    'Ahead',     3, $north, 'Truck'],
        [11, 'Abe',    'Aheadstore', 3, $south, 'Store'],
        [12, 'Fern',   'Faraway',  10, $north, 'Truck'],
    ];
    foreach ($queue as [$n, $first, $last, $days, $store, $mode]) {
        $number = $base + $n;
        [$order, $customer] = $makeOrder($number, $first, $last);
        $product = Product::create(['product_name' => "PM Lift {$last}", 'slug' => "pm-queue-{$number}-" . uniqid(), 'product_type' => 'Rental']);
        $line = OrderProduct::create(['order_id' => $order->id, 'product_id' => $product->id, 'product_name' => "PM Lift {$last}",
            'price' => 100, 'quantity' => 1, 'total' => 100, 'delivery_date' => now()->addDays($days)->format('Y-m-d'), 'delivery_time' => '09:00',
            'delivery_status' => 'Pending', 'pickup_status' => 'Pending', 'delivery_transport_mode' => $mode, 'pickup_transport_mode' => $mode,
            'delivery_store_id' => $store->id, 'pickup_store_id' => $store->id, 'hour_tracking' => 'No',
            'product_data' => ['product_type' => 'Rental', 'product_variant' => 'daily', 'product_rental_items_prices' => [], 'product_option_items' => []]]);
        $unit = $makeUnit("PMQ{$number}", $product, $store);
        EquipmentSoftAssign::create(['equipment_id' => $unit->id, 'order_id' => $order->id, 'order_product_id' => $line->id, 'assigned_by' => $driver->id]);
        $notes($order, $customer, null, null);
        $made[] = sprintf("queue %d %+d day(s) %s %s uid=%s line=%s customer=\"%s %s\"", $number, $days, $store->store_name, $mode,
            $order->unique_id, $line->unique_id, $first, $last);
    }

    return $made;
});

echo implode("\n", $made) . "\n";
echo "driver=driver@pm1032.local password=pm1032-pass-123\n";
