import XCTest
import UIKit
@testable import SearchTextField

// SwiftPM logic runner may expose no UIWindowScene. Use scene-less test window.
@available(iOS, deprecated: 26.0, message: "Scene-less UIKit test fixture")
@MainActor
final class SearchTextFieldTests: XCTestCase {
    private var window: UIWindow!
    private var hostViewController: UIViewController!
    private var field: SearchTextField!
    private var glassField: GlassSearchField!

    override func setUp() {
        super.setUp()

        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        hostViewController = UIViewController()
        window.rootViewController = hostViewController
        window.makeKeyAndVisible()
    }

    override func tearDown() {
        field?.textFieldDidEndEditing()
        glassField?.removeFromSuperview()
        field?.removeFromSuperview()
        window?.resignKey()
        window?.isHidden = true
        window?.rootViewController = nil
        field = nil
        glassField = nil
        hostViewController = nil
        window = nil
        super.tearDown()
    }

    func testDefaultStyleKeepsClassicResultsList() {
        let field = makeClassicField()
        showResults(on: field, for: "KS")

        XCTAssertNotNil(resultsTable(), "Classic style must still present results")
        XCTAssertTrue(glassEffectViews(in: window).isEmpty, "Classic style must not add glass overlays")
    }

    func testLiquidGlassControlExpandsOnSameSurface() {
        let control = makeGlassField()
        let field = control.textField

        guard let surface = glassSurface() else {
            return XCTFail("Liquid Glass control missing")
        }

        XCTAssertTrue(surface === control)
        assertCollapsedGeometry(control)
        let collapsedHeight = control.bounds.height

        showResults(on: field, for: "KS")

        guard let table = visibleResultsTable() else {
            return XCTFail("Liquid Glass results table missing")
        }

        XCTAssertTrue(glassSurface() === surface, "Query must keep same glass surface")
        XCTAssertGreaterThan(control.bounds.height, collapsedHeight)
        XCTAssertTrue(isDescendant(table, of: control), "Results table must stay inside glass control")
        XCTAssertTrue(table.window === window)
        assertExpandedGeometry(control, table)
    }

    func testSelectionHidesListAndDoesNotDuplicateCallbackAfterReuse() {
        let control = makeGlassField()
        let field = control.textField
        guard let surface = glassSurface() else {
            return XCTFail("Liquid Glass control missing")
        }

        var callbackCount = 0
        var selectedTitle: String?
        field.itemSelectionHandler = { items, index in
            callbackCount += 1
            selectedTitle = items[index].title
        }

        showResults(on: field, for: "KS")
        guard let firstTable = visibleResultsTable() else {
            return XCTFail("Results table missing before selection")
        }

        field.tableView(firstTable, didSelectRowAt: IndexPath(row: 0, section: 0))
        drainMainQueue()

        XCTAssertEqual(callbackCount, 1)
        XCTAssertEqual(selectedTitle, "KSQL")
        XCTAssertNil(visibleResultsTable())
        XCTAssertTrue(glassSurface() === surface, "Selection must keep same glass surface")
        assertCollapsedGeometry(control)

        showResults(on: field, for: "KS")
        XCTAssertNotNil(visibleResultsTable(), "Results table missing after reuse")

        field.hideResultsList()
        drainMainQueue()
        XCTAssertEqual(callbackCount, 1, "Hiding list must not trigger selection")
        XCTAssertTrue(glassSurface() === surface, "Hiding list must keep same glass surface")
        XCTAssertNil(visibleResultsTable())
        assertCollapsedGeometry(control)

        showResults(on: field, for: "KS")
        guard let thirdTable = visibleResultsTable() else {
            return XCTFail("Results table missing after reopening")
        }

        field.tableView(thirdTable, didSelectRowAt: IndexPath(row: 0, section: 0))
        drainMainQueue()

        XCTAssertEqual(callbackCount, 2, "Each selection must trigger one callback")
        XCTAssertEqual(selectedTitle, "KSQL")
        XCTAssertTrue(glassSurface() === surface)
        assertCollapsedGeometry(control)
    }

    func testZeroMatchesKeepCollapsedGlassSurface() {
        let control = makeGlassField()
        let field = control.textField
        guard let surface = glassSurface() else {
            return XCTFail("Liquid Glass control missing")
        }

        showResults(on: field, for: "ZZZ")

        XCTAssertNil(visibleResultsTable(), "No matches must hide results table")
        XCTAssertTrue(glassSurface() === surface, "No matches must keep glass surface")
        assertCollapsedGeometry(control)
    }

    func testClearAndDetachKeepNoOrphanViews() {
        let control = makeGlassField()
        let field = control.textField
        guard let surface = glassSurface() else {
            return XCTFail("Liquid Glass control missing")
        }

        showResults(on: field, for: "KS")
        XCTAssertNotNil(visibleResultsTable())

        field.text = ""
        field.textFieldDidChange()
        drainMainQueue()

        XCTAssertTrue(glassSurface() === surface, "Clearing text must keep glass surface")
        XCTAssertNil(visibleResultsTable())
        assertCollapsedGeometry(control)

        showResults(on: field, for: "KS")
        XCTAssertNotNil(visibleResultsTable())

        control.removeFromSuperview()
        drainMainQueue()

        XCTAssertNil(control.window, "Detached control must leave original window")
        XCTAssertTrue(glassEffectViews(in: window).isEmpty, "Detached control must remove glass view")
        XCTAssertTrue(resultsTables().isEmpty, "Detached control must remove results table")
    }

    func testLiquidGlassRowsGrowForAccessibilityDynamicType() {
        let control = makeGlassField()
        let field = control.textField
        field.filterItems([
            SearchTextFieldItem(
                title: "KSEA",
                subtitle: "Seattle Tacoma International Airport long runway and weather details"
            )
        ])
        showResults(on: field, for: "K")

        guard let table = visibleResultsTable() else {
            return XCTFail("Results table missing for Dynamic Type test")
        }

        let indexPath = IndexPath(row: 0, section: 0)
        field.traitOverrides.preferredContentSizeCategory = .large
        field.setNeedsLayout()
        field.layoutIfNeeded()
        control.setNeedsLayout()
        hostViewController.view.layoutIfNeeded()
        let standardHeight = field.tableView(table, heightForRowAt: indexPath)

        field.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        field.setNeedsLayout()
        field.layoutIfNeeded()
        control.setNeedsLayout()
        hostViewController.view.layoutIfNeeded()
        let accessibilityHeight = field.tableView(table, heightForRowAt: indexPath)

        XCTAssertGreaterThanOrEqual(standardHeight, 44)
        XCTAssertGreaterThan(accessibilityHeight, standardHeight, "Dynamic Type must grow liquid glass rows")
    }

    func testLiquidGlassResultsClearAboveKeyboardFrame() {
        let control = makeGlassField()
        let field = control.textField
        field.filterItems([
            SearchTextFieldItem(title: "KSEA", subtitle: "Seattle Tacoma International Airport"),
            SearchTextFieldItem(title: "KSFO", subtitle: "San Francisco International Airport"),
            SearchTextFieldItem(title: "KLAX", subtitle: "Los Angeles International Airport")
        ])
        showResults(on: field, for: "K")

        let keyboardFrame = CGRect(x: 0, y: 520, width: window.bounds.width, height: 324)
        let notification = Notification(
            name: UIResponder.keyboardWillShowNotification,
            object: nil,
            userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keyboardFrame)]
        )

        XCTAssertTrue(field.becomeFirstResponder(), "Field must become first responder")
        field.keyboardIsShowing = false
        field.keyboardWillShow(notification)
        drainMainQueue()

        guard let table = visibleResultsTable() else {
            return XCTFail("Results table missing after keyboard notification")
        }

        let tableRect = table.convert(table.bounds, to: window)
        let keyboardRect = window.convert(keyboardFrame, from: nil)
        XCTAssertLessThanOrEqual(tableRect.maxY, keyboardRect.minY + 1)

        field.keyboardWillHide(Notification(name: UIResponder.keyboardWillHideNotification))
        field.resignFirstResponder()
    }

    private func makeClassicField() -> SearchTextField {
        let field = SearchTextField(frame: CGRect(x: 24, y: 120, width: 342, height: 48))
        hostViewController.view.addSubview(field)
        hostViewController.view.layoutIfNeeded()
        field.filterItems(defaultItems)
        self.field = field
        return field
    }

    private func makeGlassField() -> GlassSearchField {
        let control = GlassSearchField(inputHeight: 48)
        control.translatesAutoresizingMaskIntoConstraints = false
        hostViewController.view.addSubview(control)
        NSLayoutConstraint.activate([
            control.leadingAnchor.constraint(equalTo: hostViewController.view.leadingAnchor, constant: 24),
            control.trailingAnchor.constraint(equalTo: hostViewController.view.trailingAnchor, constant: -24),
            control.topAnchor.constraint(equalTo: hostViewController.view.topAnchor, constant: 120)
        ])
        hostViewController.view.layoutIfNeeded()
        control.textField.filterItems(defaultItems)
        hostViewController.view.layoutIfNeeded()
        glassField = control
        field = control.textField
        return control
    }

    private var defaultItems: [SearchTextFieldItem] {
        [
            SearchTextFieldItem(title: "KSQL"),
            SearchTextFieldItem(title: "KSEA"),
            SearchTextFieldItem(title: "KLAX")
        ]
    }

    private func showResults(on field: SearchTextField, for query: String) {
        field.text = query
        field.textFieldDidChange()
        field.setNeedsLayout()
        field.layoutIfNeeded()
        hostViewController.view.setNeedsLayout()
        hostViewController.view.layoutIfNeeded()
        drainMainQueue()
    }

    private func drainMainQueue() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        hostViewController.view.layoutIfNeeded()
    }

    private func resultsTable() -> UITableView? {
        resultsTables().first
    }

    private func visibleResultsTable() -> UITableView? {
        resultsTables().first { !$0.isHidden && $0.bounds.height > 0 }
    }

    private func resultsTables() -> [UITableView] {
        descendants(of: window).compactMap { $0 as? UITableView }
    }

    private func glassSurface() -> UIVisualEffectView? {
        glassEffectViews(in: hostViewController.view).first
    }

    private func glassEffectViews(in root: UIView) -> [UIVisualEffectView] {
        descendants(of: root).compactMap { view in
            guard let effectView = view as? UIVisualEffectView,
                  effectView.effect is UIGlassEffect else {
                return nil
            }
            return effectView
        }
    }

    private func assertCollapsedGeometry(
        _ control: GlassSearchField,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let controlRect = control.convert(control.bounds, to: window)
        let fieldRect = control.textField.convert(control.textField.bounds, to: window)
        XCTAssertEqual(controlRect.minX, fieldRect.minX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.maxX, fieldRect.maxX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.minY, fieldRect.minY, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.maxY, fieldRect.maxY, accuracy: 0.5, file: file, line: line)
    }

    private func assertExpandedGeometry(
        _ control: GlassSearchField,
        _ table: UITableView,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let controlRect = control.convert(control.bounds, to: window)
        let fieldRect = control.textField.convert(control.textField.bounds, to: window)
        let tableRect = table.convert(table.bounds, to: window)
        XCTAssertEqual(controlRect.minX, fieldRect.minX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.maxX, fieldRect.maxX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.minX, tableRect.minX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.maxX, tableRect.maxX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.minY, fieldRect.minY, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(tableRect.minY, fieldRect.maxY, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(controlRect.maxY, tableRect.maxY, accuracy: 0.5, file: file, line: line)
    }

    private func isDescendant(_ view: UIView, of ancestor: UIView) -> Bool {
        var current: UIView? = view
        while let candidate = current {
            if candidate === ancestor {
                return true
            }
            current = candidate.superview
        }
        return false
    }

    private func descendants(of view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(descendants)
    }
}
