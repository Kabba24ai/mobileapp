//
//  EquipmentLightPages.swift
//  RentnKing — Equipment, light look (2026-12-18)
//
//  A page of the light Equipment screens that opens on top of another one: the header with
//  Back and a title, and a column of cards that scrolls.
//

import UIKit

class LightPageViewController: UIViewController, UIGestureRecognizerDelegate {

    let scroll = UIScrollView()
    let stack = UIStackView.light(spacing: 11)
    private let heading: String

    init(title: String) {
        heading = title
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Something a person would lose by leaving.
    var hasUnsavedWork: Bool { false }
    var unsavedQuestion: String { "What you entered is not saved yet." }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        view.backgroundColor = LightTheme.page
        navigationItem.title = heading
        navigationItem.hidesBackButton = true
        navigationItem.leftBarButtonItem = LightChrome.barButton(LightRoundButton.back("Back") { [weak self] in self?.goBack() })
        LightChrome.dress(navigationItem)

        scroll.keyboardDismissMode = .interactive
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        // On an iPad the column stays readable.
        let width = stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -2 * LightTheme.margin)
        width.priority = .init(999)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: LightTheme.margin),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -30),
            stack.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 700),
            scroll.contentLayoutGuide.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            width,
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AppUtility.PortraitMode()
        navigationController?.setNavigationBarHidden(false, animated: animated)
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        navigationController?.interactivePopGestureRecognizer?.delegate = self
        tabBarController?.tabBar.isHidden = true
        LightChrome.enter(self)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        LightChrome.leave(self)
    }

    /// Swiping back would lose the work without a word.
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { !hasUnsavedWork }

    func goBack() {
        view.endEditing(true)
        guard hasUnsavedWork else { return leave() }
        LightAlert.show(on: self, title: "Leave without saving?", message: unsavedQuestion, actions: [
            .init(title: "Stay here", style: .cancel),
            .init(title: "Leave", style: .destructive) { [weak self] in self?.leave() },
        ])
    }

    func leave() { navigationController?.popViewController(animated: true) }

    /// Brings a field that needs attention into view, and VoiceOver to it.
    func showProblem(_ text: String, at field: LightField) {
        field.show(problem: text)
        view.layoutIfNeeded()
        scroll.scrollRectToVisible(field.convert(field.bounds, to: scroll).insetBy(dx: 0, dy: -20), animated: true)
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}
