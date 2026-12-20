<?php
// Staging-only data for ReleaseReview1034UITests. NEVER run against production.
//
//   DB_DATABASE=<staging> APP_ENV=<local|staging|testing> php artisan tinker --execute="require '<path>/ReleaseReview1034StagingSeed.php';"
//
// Adds, to a seeded damage fleet with driver@edm.test, three one-line deliveries of "Track Loader TL-100" for today:
//   91001  at the customer's site; its machine TL-0031 can be swapped for TL-0032 (same name, other ID)
//   91002  at the customer's site: the office deletes this order while the phone is offline
//   91003  at the customer's site: an ordinary delivery that must still sync
// Every person, machine and order is invented.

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
use App\Models\Orders\OrderProduct;
use Illuminate\Support\Str;

if (app()->environment('production')) { echo "REFUSED: production\n"; return; }
if (Order::where('order_number', '91001')->exists()) { echo "ALREADY SEEDED\n"; return; }

$driver = User::where('email', 'driver@edm.test')->firstOrFail();
$like = Equipment::where('equipment_id', 'TL-0005')->firstOrFail();

$category = CustomerAdminCategory::create(['category_name' => 'Delivery condition']);
$template = CustomerAdminTemplate::create(['template_name' => 'Track loader delivery', 'active_template' => true]);
foreach ([['Any body damage at delivery?', 'Any body damage at return?', ['No damage', 'Damaged']], ['Keys handed over?', 'Keys returned?', ['Yes', 'No']]] as $n => [$out, $in, $answers]) {
    $q = CustomerAdminQuestion::create(['question_name' => $out, 'category_id' => $category->id, 'question_delivery_text' => $out, 'question_return_text' => $in, 'required_question' => true]);
    foreach ($answers as $i => $a) { CustomerAdminQuestionAnswer::create(['answer_delivery_text' => $a, 'answer_return_text' => $a, 'question_id' => $q->id, 'index_number' => $i + 1]); }
    CustomerAdminTemplateQuestion::create(['template_id' => $template->id, 'question_id' => $q->id, 'index_number' => $n + 1]);
}
$master = ChecklistMaster::create(['checklist_system_name' => 'Track loader delivery', 'customer_admin_template_id' => $template->id,
    'rental_ready_template_id' => ChecklistMaster::find($like->checklist_master_id)?->rental_ready_template_id]);

$unit = function (string $code) use ($like, $master): Equipment {
    $u = $like->replicate(['unique_id']);
    $u->forceFill(['unique_id' => 'EQP-REV-' . $code, 'equipment_id' => $code, 'serial_number' => 'NL' . $code, 'current_status' => 'available', 'checklist_master_id' => $master->id])->save();

    return $u;
};
$unit('TL-0032');

foreach ([['91001', 'TL-0031', 'Jordan', 'Sample'], ['91002', 'TL-0033', 'Riley', 'Placeholder'], ['91003', 'TL-0034', 'Pat', 'Example']] as [$number, $code, $first, $last]) {
    $customer = Customer::create(['first_name' => $first, 'last_name' => $last, 'email' => strtolower($first) . '@example.test']);
    $order = Order::create(['order_number' => $number, 'order_date' => now()->format('Y-m-d'), 'customer_name' => "$first $last", 'customer_id' => $customer->id, 'grand_total' => 350]);
    $line = OrderProduct::create(['order_id' => $order->id, 'product_id' => $like->assigned_product_id, 'product_name' => $like->equipment_name,
        'price' => 350, 'quantity' => 1, 'total' => 350, 'delivery_date' => now()->format('Y-m-d'), 'delivery_status' => 'Pending', 'pickup_status' => 'Pending',
        'delivery_transport_mode' => 'Truck', 'pickup_transport_mode' => 'Truck', 'delivery_store_id' => $like->store_id, 'pickup_store_id' => $like->store_id,
        'hour_tracking' => 'No', 'delivery_by' => $driver->id,
        'product_data' => ['product_type' => 'Rental', 'product_variant' => 'daily', 'product_rental_items_prices' => [], 'product_option_items' => []]]);
    EquipmentSoftAssign::create(['equipment_id' => $unit($code)->id, 'order_id' => $order->id, 'order_product_id' => $line->id, 'assigned_by' => $driver->id]);
    echo "$number line={$line->unique_id} unit=$code order={$order->unique_id} id={$order->id}\n";
}
