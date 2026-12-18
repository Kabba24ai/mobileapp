import UIKit

final class DamageStoryViewController: UIViewController {
    var onOpenFindings: ((Int) -> Void)?
    init(unitId: String, known: DamageUnit?) { super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
