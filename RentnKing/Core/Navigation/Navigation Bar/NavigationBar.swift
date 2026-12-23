//
//  NavigationBar.swift
//  Now TV!
//
//  Created by Jigar Khatri on 28/02/23.
//

import UIKit

protocol NavigationDelegate {
    func selectSearch()
}

class NavigationBar: UIView {

    var delegate: NavigationDelegate?

    @IBOutlet private weak var contentView: UIView!
    @IBOutlet private weak var imgLogo: UIImageView?
    @IBOutlet private weak var imgSearch: UIImageView!
    @IBOutlet private weak var btnSearch: UIButton!

    
    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
    }
    
    private func commonInit() {
        backgroundColor = .clear
        clipsToBounds = true
        
        Bundle.main.loadNibNamed("NavigationBar", owner: self, options: nil)
        addSubview(contentView)
        contentView.frame = self.bounds
        contentView.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        contentView.backgroundColor = .clear
        setSearchButton(isHidden: false)
    }
}


//MARK: - BUTTON ACTION
extension NavigationBar{
    func setSearchButton(isHidden:Bool){
        self.btnSearch.isHidden = isHidden
        self.imgSearch.isHidden = isHidden
    }
    @IBAction func btnSearchClicked(_ sender: UIButton) {
        if let delegate = self.delegate{
            delegate.selectSearch()
        }
    }
}


// MARK: - Home's brand panel (1.0.35, owner's Option C)
extension NavigationBar {

    static let brandPanelIdentifier = "home.brand"

    /// Home only: the original KABBA.AI logo, larger and at its own aspect ratio, centred on a solid black rounded
    /// panel whose left and right edges line up with the outer edges of `grid`. Settings keeps the plain logo.
    /// The bar's height is the caller's (Home sets it to fit the panel).
    @discardableResult
    func showBrandPanel(alignedWith grid: UIView, logoHeight: CGFloat) -> UIView? {
        if let panel = subviews.first(where: { $0.accessibilityIdentifier == Self.brandPanelIdentifier }) { return panel }
        guard let logo = imgLogo, let image = logo.image, image.size.height > 0 else { return nil }
        logo.isHidden = true
        clipsToBounds = false               // the panel's soft shadow

        let panel = UIView()
        panel.accessibilityIdentifier = Self.brandPanelIdentifier
        panel.backgroundColor = .black
        panel.layer.cornerRadius = 16
        panel.layer.cornerCurve = .continuous
        panel.layer.shadowColor = UIColor.black.cgColor
        panel.layer.shadowOpacity = 0.16
        panel.layer.shadowRadius = 5
        panel.layer.shadowOffset = CGSize(width: 0, height: 2)
        panel.isUserInteractionEnabled = false
        panel.translatesAutoresizingMaskIntoConstraints = false

        let big = UIImageView(image: image)
        big.contentMode = .scaleAspectFit
        big.isAccessibilityElement = logo.isAccessibilityElement
        big.accessibilityLabel = logo.accessibilityLabel
        big.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(big)
        insertSubview(panel, at: 0)          // under the bar's own (invisible) search button

        let width = big.widthAnchor.constraint(equalTo: big.heightAnchor, multiplier: image.size.width / image.size.height)
        let height = big.heightAnchor.constraint(equalToConstant: logoHeight)
        height.priority = .defaultHigh       // narrower than the logo wants: the logo shrinks, never clips
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: grid.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: grid.trailingAnchor),
            panel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            big.centerXAnchor.constraint(equalTo: panel.centerXAnchor),
            big.centerYAnchor.constraint(equalTo: panel.centerYAnchor),
            big.leadingAnchor.constraint(greaterThanOrEqualTo: panel.leadingAnchor, constant: (logoHeight * 0.6).rounded()),
            big.topAnchor.constraint(greaterThanOrEqualTo: panel.topAnchor, constant: (logoHeight * 0.5).rounded()),
            width, height,
        ])
        return panel
    }

    /// The bar's height on Home with the panel: the logo, half its height of black above and below, and the bar's margins.
    static func brandBarHeight(logoHeight: CGFloat) -> CGFloat {
        logoHeight + 2 * (logoHeight * 0.5).rounded() + 16
    }
}
