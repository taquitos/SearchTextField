import UIKit

/// An editable search field that expands to show its matches on the same Liquid Glass surface.
/// Constrain its top and horizontal edges. Its intrinsic height includes the visible results.
public final class GlassSearchField: UIVisualEffectView {
    public let textField = SearchTextField(frame: .zero)

    private let inputHeight: CGFloat
    private let separator = UIView()
    private weak var resultsTable: UITableView?
    private var resultsHeight: CGFloat = 0

    public init(inputHeight: CGFloat = 44) {
        self.inputHeight = max(44, inputHeight)
        super.init(effect: UIGlassEffect(style: .regular))
        configure()
    }

    public required init?(coder: NSCoder) {
        inputHeight = 44
        super.init(coder: coder)
        effect = UIGlassEffect(style: .regular)
        configure()
    }

    private func configure() {
        cornerConfiguration = .corners(radius: .fixed(inputHeight / 2))
        clipsToBounds = true
        textField.glassControl = self
        textField.borderStyle = .none
        textField.backgroundColor = .clear
        separator.backgroundColor = .separator
        separator.isHidden = true
        separator.isUserInteractionEnabled = false
        contentView.addSubview(textField)
        contentView.addSubview(separator)
    }

    public override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: inputHeight + resultsHeight)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let width = contentView.bounds.width
        textField.frame = CGRect(x: 0, y: 0, width: width, height: inputHeight)
        resultsTable?.frame = CGRect(x: 0, y: inputHeight, width: width, height: max(0, contentView.bounds.height - inputHeight))
        let pixel = 1 / max(1, traitCollection.displayScale)
        separator.frame = CGRect(x: 16, y: inputHeight - pixel, width: max(0, width - 32), height: pixel)
    }

    func displayResults(_ table: UITableView?, height: CGFloat) {
        if resultsTable !== table {
            resultsTable?.removeFromSuperview()
            if let table { contentView.addSubview(table) }
            resultsTable = table
        }
        separator.isHidden = table == nil
        guard resultsHeight != height else { return }
        resultsHeight = height
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }
}
