//
//  SearchTextField.swift
//  SearchTextField
//
//  Created by Alejandro Pasccon on 4/20/16.
//  Copyright © 2016 Alejandro Pasccon. All rights reserved.
//

import UIKit

open class SearchTextField: UITextField {

    
    ////////////////////////////////////////////////////////////////////////
    // Public interface
    
    /// Maximum number of results to be shown in the suggestions list
    open var maxNumberOfResults = 0
    
    /// Maximum height of the results list
    open var maxResultsListHeight = 0
    
    /// Indicate if this field has been interacted with yet
    open var interactedWith = false
    
    /// Indicate if keyboard is showing or not
    open var keyboardIsShowing = false

    /// How long to wait before deciding typing has stopped
    open var typingStoppedDelay = 0.8
    
    /// Set your custom visual theme, or just choose between pre-defined SearchTextFieldTheme.lightTheme() and SearchTextFieldTheme.darkTheme() themes
    open var theme = SearchTextFieldTheme.lightTheme() {
        didSet {
            tableView?.reloadData()
            buildSearchTableView()
            
            if let placeholderColor = theme.placeholderColor {
                if let placeholderString = placeholder {
                    self.attributedPlaceholder = NSAttributedString(string: placeholderString, attributes: [NSAttributedString.Key.foregroundColor: placeholderColor])
                }
                
                self.placeholderLabel?.textColor = placeholderColor
            }
           
            if let hightlightedFont = self.highlightAttributes[.font] as? UIFont {
                self.highlightAttributes[.font] = hightlightedFont.withSize(self.theme.font.pointSize)
            }
        }
    }

    /// Show the suggestions list without filter when the text field is focused
    open var startVisible = false
    
    /// Show the suggestions list without filter even if the text field is not focused
    open var startVisibleWithoutInteraction = false {
        didSet {
            if startVisibleWithoutInteraction {
                textFieldDidChange()
            }
        }
    }
    
    /// Set an array of SearchTextFieldItem's to be used for suggestions
    open func filterItems(_ items: [SearchTextFieldItem]) {
        filterDataSource = items
    }
    
    /// Set an array of strings to be used for suggestions
    open func filterStrings(_ strings: [String]) {
        var items = [SearchTextFieldItem]()
        
        for value in strings {
            items.append(SearchTextFieldItem(title: value))
        }
        
        filterItems(items)
    }
    
    /// Closure to handle when the user pick an item
    open var itemSelectionHandler: SearchTextFieldItemHandler?
    
    /// Closure to handle when the user stops typing
    open var userStoppedTypingHandler: (() -> Void)?
    
    /// Set your custom set of attributes in order to highlight the string found in each item
    open var highlightAttributes: [NSAttributedString.Key: AnyObject] = [.font: UIFont.boldSystemFont(ofSize: 10)]
    
    /// Start showing the default loading indicator, useful for searches that take some time.
    open func showLoadingIndicator() {
        self.rightViewMode = .always
        indicator.startAnimating()
    }
    
    /// Force the results list to adapt to RTL languages
    open var forceRightToLeft = false
    
    /// Hide the default loading indicator
    open func stopLoadingIndicator() {
        self.rightViewMode = .never
        indicator.stopAnimating()
    }
    
    /// When InlineMode is true, the suggestions appear in the same line than the entered string. It's useful for email domains suggestion for example.
    open var inlineMode: Bool = false {
        didSet {
            if inlineMode == true {
                autocorrectionType = .no
                spellCheckingType = .no
                removeResultsListViews()
            } else {
                placeholderLabel?.removeFromSuperview()
                placeholderLabel = nil
            }
            setNeedsLayout()
        }
    }
    
    /// Only valid when InlineMode is true. The suggestions appear after typing the provided string (or even better a character like '@')
    open var startFilteringAfter: String?
    
    /// Min number of characters to start filtering
    open var minCharactersNumberToStartFiltering: Int = 0

    /// Force no filtering (display the entire filtered data source)
    open var forceNoFiltering: Bool = false
    
    /// If startFilteringAfter is set, and startSuggestingImmediately is true, the list of suggestions appear immediately
    open var startSuggestingImmediately = false
    
    /// Allow to decide the comparision options
    open var comparisonOptions: NSString.CompareOptions = [.caseInsensitive]
    
    /// Set the results list's header
    open var resultsListHeader: UIView?

    // Move the table around to customize for your layout
    open var tableXOffset: CGFloat = 0.0
    open var tableYOffset: CGFloat = 0.0
    open var tableCornerRadius: CGFloat = 2.0
    open var tableBottomMargin: CGFloat = 10.0
    
    ////////////////////////////////////////////////////////////////////////
    // Private implementation
    
    fileprivate var tableView: UITableView?
    weak var glassControl: GlassSearchField?
    fileprivate var fontConversionRate: CGFloat = 0.7
    fileprivate var keyboardFrame: CGRect?
    fileprivate var timer: Timer? = nil
    fileprivate var placeholderLabel: UILabel?
    fileprivate static let cellIdentifier = "APSearchTextFieldCell"
    fileprivate let indicator = UIActivityIndicatorView(style: .medium)
    fileprivate var hasConfiguredTargets = false
    
    fileprivate var filteredResults = [SearchTextFieldItem]()
    fileprivate var filterDataSource = [SearchTextFieldItem]() {
        didSet {
            filter(forceShowAll: forceNoFiltering)
            buildSearchTableView()
            
            if startVisibleWithoutInteraction {
                textFieldDidChange()
            }
        }
    }
    
    fileprivate var currentInlineItem = ""
    
    deinit {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
    
    open override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)

        if window !== newWindow {
            removeResultsListViews()
        }
        if newWindow == nil {
            timer?.invalidate()
            timer = nil
            keyboardIsShowing = false
            keyboardFrame = nil
        }
    }
    
    override open func willMove(toSuperview newSuperview: UIView?) {
        super.willMove(toSuperview: newSuperview)

        guard newSuperview != nil, !hasConfiguredTargets else { return }
        hasConfiguredTargets = true
        addTarget(self, action: #selector(textFieldDidChange), for: .editingChanged)
        addTarget(self, action: #selector(textFieldDidBeginEditing), for: .editingDidBegin)
        addTarget(self, action: #selector(textFieldDidEndEditing), for: .editingDidEnd)
        addTarget(self, action: #selector(textFieldDidEndEditingOnExit), for: .editingDidEndOnExit)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(keyboardWillShow(_:)), name: UIResponder.keyboardWillShowNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardWillHide(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardDidChangeFrame(_:)), name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitPreferredContentSizeCategory.self]) {
            (field: SearchTextField, _: UITraitCollection) in
            guard field.isLiquidGlassResultsList else { return }
            field.tableView?.reloadData()
            field.redrawSearchTableView()
        }
    }
    
    override open func layoutSubviews() {
        super.layoutSubviews()
        
        if inlineMode {
            buildPlaceholderLabel()
        } else {
            buildSearchTableView()
        }
        
        // Create the loading indicator
        indicator.hidesWhenStopped = true
        self.rightView = indicator
    }

    override open func rightViewRect(forBounds bounds: CGRect) -> CGRect {
        var rightFrame = super.rightViewRect(forBounds: bounds)
        rightFrame.origin.x -= 5
        return rightFrame
    }

    fileprivate var isLiquidGlassResultsList: Bool {
        return glassControl != nil
    }

    fileprivate var liquidGlassTitleFont: UIFont {
        return UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
    }

    fileprivate var liquidGlassSubtitleFont: UIFont {
        return UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
    }

    fileprivate var liquidGlassRowHeight: CGFloat {
        let titleFont = liquidGlassTitleFont
        let subtitleFont = liquidGlassSubtitleFont
        return max(44, ceil(titleFont.lineHeight + subtitleFont.lineHeight + 16))
    }

    fileprivate func removeResultsListViews() {
        tableView?.removeFromSuperview()
        glassControl?.displayResults(nil, height: 0)
    }

    fileprivate func buildSearchTableView() {
        let table = tableView ?? UITableView(frame: .zero, style: .plain)
        tableView = table
        table.dataSource = self
        table.delegate = self
        table.tableHeaderView = resultsListHeader
        table.semanticContentAttribute = forceRightToLeft ? .forceRightToLeft : .unspecified
        table.contentInsetAdjustmentBehavior = .never
        table.clipsToBounds = true

        if isLiquidGlassResultsList {
            table.backgroundColor = .clear
            table.isOpaque = false
            table.layer.borderWidth = 0
            table.layer.cornerRadius = 0
            table.separatorColor = .separator
            table.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
            table.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 6, right: 0)
        } else {
            table.backgroundColor = theme.bgColor
            table.layer.borderWidth = theme.borderWidth > 0 ? theme.borderWidth : 0.5
            table.layer.borderColor = theme.borderColor.cgColor
            table.layer.cornerRadius = tableCornerRadius
            table.separatorColor = theme.separatorColor
            table.separatorInset = .zero
            table.contentInset = .zero
        }
        redrawSearchTableView()
    }

    fileprivate func buildPlaceholderLabel() {
        var newRect = self.placeholderRect(forBounds: self.bounds)
        var caretRect = self.caretRect(for: self.beginningOfDocument)
        let textRect = self.textRect(forBounds: self.bounds)
        
        if let range = textRange(from: beginningOfDocument, to: endOfDocument) {
            caretRect = self.firstRect(for: range)
        }
        
        newRect.origin.x = caretRect.origin.x + caretRect.size.width + textRect.origin.x
        newRect.size.width = newRect.size.width - newRect.origin.x
        
        if let placeholderLabel = placeholderLabel {
            placeholderLabel.font = self.font
            placeholderLabel.frame = newRect
        } else {
            placeholderLabel = UILabel(frame: newRect)
            placeholderLabel?.font = self.font
            placeholderLabel?.backgroundColor = UIColor.clear
            placeholderLabel?.lineBreakMode = .byClipping
            
            if let placeholderColor = self.attributedPlaceholder?.attribute(NSAttributedString.Key.foregroundColor, at: 0, effectiveRange: nil) as? UIColor {
                placeholderLabel?.textColor = placeholderColor
            } else {
                placeholderLabel?.textColor = UIColor ( red: 0.8, green: 0.8, blue: 0.8, alpha: 1.0 )
            }
            
            self.addSubview(placeholderLabel!)
        }
    }
    
    fileprivate func redrawSearchTableView() {
        guard let window, let table = tableView, !inlineMode, interactedWith, !filteredResults.isEmpty else {
            removeResultsListViews()
            return
        }

        let fieldFrame = convert(bounds, to: window)
        let width = isLiquidGlassResultsList ? fieldFrame.width : max(0, fieldFrame.width - 4)
        let rowHeight = isLiquidGlassResultsList ? liquidGlassRowHeight : theme.cellHeight
        table.estimatedRowHeight = rowHeight
        table.bounds.size.width = width
        table.layoutIfNeeded()

        let visibleFrame = window.safeAreaLayoutGuide.layoutFrame
        var bottom = visibleFrame.maxY
        if keyboardIsShowing, let keyboardFrame {
            let keyboard = window.windowScene.map { window.convert(keyboardFrame, from: $0.screen.coordinateSpace) } ?? keyboardFrame
            if keyboard.maxX > fieldFrame.minX && keyboard.minX < fieldFrame.maxX {
                bottom = min(bottom, keyboard.minY)
            }
        }
        let gap: CGFloat = isLiquidGlassResultsList ? 0 : 2
        let belowY = fieldFrame.maxY + gap + tableYOffset
        let aboveY = fieldFrame.minY - gap + tableYOffset
        let below = max(0, bottom - belowY)
        let above = max(0, aboveY - visibleFrame.minY)
        let opensUp = !isLiquidGlassResultsList && below < rowHeight && above > below
        let availableHeight = opensUp ? above : below
        let desiredHeight = table.contentSize.height + table.contentInset.top + table.contentInset.bottom
        let limit = maxResultsListHeight > 0 ? CGFloat(maxResultsListHeight) : CGFloat.greatestFiniteMagnitude
        let height = min(desiredHeight, limit, max(0, availableHeight - (desiredHeight > availableHeight ? tableBottomMargin : 0)))
        let frame = CGRect(x: fieldFrame.minX + 2 + tableXOffset,
                           y: opensUp ? aboveY - height : belowY,
                           width: width, height: height)
        guard height > 0 else {
            removeResultsListViews()
            return
        }

        if let glassControl {
            glassControl.displayResults(table, height: height)
        } else {
            if table.superview !== window { window.addSubview(table) }
            table.frame = frame
        }
        table.isHidden = false
    }

    // Handle keyboard events
    @objc open func keyboardWillShow(_ notification: Notification) {
        if !keyboardIsShowing && isEditing {
            keyboardIsShowing = true
            if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue {
                self.keyboardFrame = keyboardFrame.cgRectValue
            }
            interactedWith = true
            redrawSearchTableView()
        }
    }
    
    @objc open func keyboardWillHide(_ notification: Notification) {
        if keyboardIsShowing {
            keyboardIsShowing = false
            keyboardFrame = nil
            redrawSearchTableView()
        }
    }
    
    @objc open func keyboardDidChangeFrame(_ notification: Notification) {
        guard keyboardIsShowing, let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue else { return }
        keyboardFrame = frame.cgRectValue
        redrawSearchTableView()
    }

    @objc open func typingDidStop() {
        self.userStoppedTypingHandler?()
    }
    
    // Handle text field changes
    @objc open func textFieldDidChange() {
        if !inlineMode && tableView == nil {
            buildSearchTableView()
        }
        
        interactedWith = true
        
        // Detect pauses while typing
        timer?.invalidate()
        timer = Timer.scheduledTimer(timeInterval: typingStoppedDelay, target: self, selector: #selector(typingDidStop), userInfo: nil, repeats: false)
        
        if text!.isEmpty {
            clearResults()
            tableView?.reloadData()
            if startVisible || startVisibleWithoutInteraction {
                filter(forceShowAll: true)
            }
            self.placeholderLabel?.text = ""
        } else {
            filter(forceShowAll: forceNoFiltering)
        }
        
        if inlineMode { buildPlaceholderLabel() }
    }
    
    @objc open func textFieldDidBeginEditing() {
        interactedWith = true
        if (startVisible || startVisibleWithoutInteraction) && text!.isEmpty {
            clearResults()
            filter(forceShowAll: true)
        }
        placeholderLabel?.attributedText = nil
    }
    
    @objc open func textFieldDidEndEditing() {
        interactedWith = false
        timer?.invalidate()
        clearResults()
        tableView?.reloadData()
        placeholderLabel?.attributedText = nil
    }
    
    @objc open func textFieldDidEndEditingOnExit() {
        if let firstElement = filteredResults.first {
            if let itemSelectionHandler = self.itemSelectionHandler {
                itemSelectionHandler(filteredResults, 0)
            }
            else {
                if inlineMode, let filterAfter = startFilteringAfter {
                    let stringElements = self.text?.components(separatedBy: filterAfter)
                    
                    self.text = stringElements!.first! + filterAfter + firstElement.title
                } else {
                    self.text = firstElement.title
                }
            }
        }
    }
    
    open func hideResultsList() {
        interactedWith = false
        removeResultsListViews()
    }

    fileprivate func filter(forceShowAll addAll: Bool) {
        filteredResults.removeAll(keepingCapacity: true)
        
        let query = text ?? ""
        if query.count < minCharactersNumberToStartFiltering {
            tableView?.reloadData()
            removeResultsListViews()
            return
        }
        
        for item in filterDataSource {
            
            if !inlineMode {
                // Find text in title and subtitle
                let titleFilterRange = (item.title as NSString).range(of: query, options: comparisonOptions)
                let subtitleFilterRange = item.subtitle != nil ? (item.subtitle! as NSString).range(of: query, options: comparisonOptions) : NSMakeRange(NSNotFound, 0)
                
                if titleFilterRange.location != NSNotFound || subtitleFilterRange.location != NSNotFound || addAll {
                    if isLiquidGlassResultsList {
                        filteredResults.append(item)
                        continue
                    }
                    item.attributedTitle = NSMutableAttributedString(string: item.title)
                    item.attributedSubtitle = NSMutableAttributedString(string: (item.subtitle != nil ? item.subtitle! : ""))
                    
                    if titleFilterRange.location != NSNotFound {
                        item.attributedTitle!.setAttributes(highlightAttributes, range: titleFilterRange)
                    }
                    
                    if subtitleFilterRange.location != NSNotFound {
                        item.attributedSubtitle!.setAttributes(highlightAttributesForSubtitle(), range: subtitleFilterRange)
                    }
                    
                    filteredResults.append(item)
                }
            } else {
                var textToFilter = query.lowercased()
                
                if inlineMode, let filterAfter = startFilteringAfter {
                    if let suffixToFilter = textToFilter.components(separatedBy: filterAfter).last, (suffixToFilter != "" || startSuggestingImmediately == true), textToFilter != suffixToFilter {
                        textToFilter = suffixToFilter
                    } else {
                        placeholderLabel?.text = ""
                        return
                    }
                }
                
                if item.title.lowercased().hasPrefix(textToFilter) {
                    let indexFrom = textToFilter.index(textToFilter.startIndex, offsetBy: textToFilter.count)
                    let itemSuffix = item.title[indexFrom...]
                    
                    item.attributedTitle = NSMutableAttributedString(string: String(itemSuffix))
                    filteredResults.append(item)
                }
            }
        }
        
        tableView?.reloadData()
        
        if inlineMode {
            handleInlineFiltering()
        } else {
            redrawSearchTableView()
        }
    }
    
    // Clean filtered results
    fileprivate func clearResults() {
        filteredResults.removeAll()
        removeResultsListViews()
    }

    private func glassText(_ string: String, font: UIFont, color: UIColor) -> NSAttributedString {
        let result = NSMutableAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        guard let query = text, !query.isEmpty else { return result }
        let range = (string as NSString).range(of: query, options: comparisonOptions)
        if range.location != NSNotFound {
            var attributes = highlightAttributes
            attributes[.font] = UIFont.systemFont(ofSize: font.pointSize, weight: .bold)
            result.addAttributes(attributes, range: range)
        }
        return result
    }

    // Look for Font attribute, and if it exists, adapt to the subtitle font size
    fileprivate func highlightAttributesForSubtitle() -> [NSAttributedString.Key: AnyObject] {
        var highlightAttributesForSubtitle = [NSAttributedString.Key: AnyObject]()
        
        for attr in highlightAttributes {
            if attr.0 == NSAttributedString.Key.font {
                let fontName = (attr.1 as! UIFont).fontName
                let pointSize = (attr.1 as! UIFont).pointSize * fontConversionRate
                highlightAttributesForSubtitle[attr.0] = UIFont(name: fontName, size: pointSize)
            } else {
                highlightAttributesForSubtitle[attr.0] = attr.1
            }
        }
        
        return highlightAttributesForSubtitle
    }
    
    // Handle inline behaviour
    func handleInlineFiltering() {
        if let text = self.text {
            if text == "" {
                self.placeholderLabel?.attributedText = nil
            } else {
                if let firstResult = filteredResults.first {
                    self.placeholderLabel?.attributedText = firstResult.attributedTitle
                } else {
                    self.placeholderLabel?.attributedText = nil
                }
            }
        }
    }
    

}

extension SearchTextField: UITableViewDelegate, UITableViewDataSource {
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if maxNumberOfResults > 0 {
            return min(filteredResults.count, maxNumberOfResults)
        } else {
            return filteredResults.count
        }
    }
    
    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if isLiquidGlassResultsList {
            let reuseIdentifier = "GlassSearchResult"
            let cell = tableView.dequeueReusableCell(withIdentifier: reuseIdentifier)
                ?? UITableViewCell(style: .subtitle, reuseIdentifier: reuseIdentifier)
            let item = filteredResults[indexPath.row]
            var content = UIListContentConfiguration.subtitleCell()
            let subtitleColor = traitCollection.accessibilityContrast == .high ? UIColor.label : UIColor.label.withAlphaComponent(0.82)
            content.attributedText = glassText(item.title, font: liquidGlassTitleFont, color: .label)
            content.secondaryAttributedText = item.subtitle.map { glassText($0, font: liquidGlassSubtitleFont, color: subtitleColor) }
            content.textProperties.color = .label
            content.secondaryTextProperties.color = subtitleColor
            content.textProperties.font = liquidGlassTitleFont
            content.secondaryTextProperties.font = liquidGlassSubtitleFont
            content.textProperties.numberOfLines = 1
            content.secondaryTextProperties.numberOfLines = 0
            content.image = item.image
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16)
            content.textToSecondaryTextVerticalPadding = 1
            cell.contentConfiguration = content
            cell.backgroundConfiguration = .clear()
            cell.selectedBackgroundView = UIView()
            cell.selectedBackgroundView?.backgroundColor = .tertiarySystemFill
            cell.isAccessibilityElement = true
            cell.accessibilityLabel = [item.title, item.subtitle].compactMap { $0 }.joined(separator: ", ")
            cell.accessibilityTraits.insert(.button)
            return cell
        }

        var cell = tableView.dequeueReusableCell(withIdentifier: SearchTextField.cellIdentifier)
        
        if cell == nil {
            cell = UITableViewCell(style: .subtitle, reuseIdentifier: SearchTextField.cellIdentifier)
        }
        
        cell!.backgroundColor = UIColor.clear
        cell!.layoutMargins = UIEdgeInsets.zero
        cell!.preservesSuperviewLayoutMargins = false
        cell!.textLabel?.font = theme.font
        cell!.detailTextLabel?.font = UIFont(name: theme.font.fontName, size: theme.font.pointSize * fontConversionRate)
        cell!.textLabel?.textColor = theme.fontColor
        cell!.detailTextLabel?.textColor = theme.subtitleFontColor
        
        cell!.textLabel?.text = filteredResults[(indexPath as NSIndexPath).row].title
        cell!.detailTextLabel?.text = filteredResults[(indexPath as NSIndexPath).row].subtitle
        cell!.textLabel?.attributedText = filteredResults[(indexPath as NSIndexPath).row].attributedTitle
        cell!.detailTextLabel?.attributedText = filteredResults[(indexPath as NSIndexPath).row].attributedSubtitle
        
        cell!.imageView?.image = filteredResults[(indexPath as NSIndexPath).row].image
        
        cell!.selectionStyle = .none
        
        return cell!
    }
    
    public func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard isLiquidGlassResultsList else { return theme.cellHeight }

        let item = filteredResults[indexPath.row]
        let titleFont = liquidGlassTitleFont
        let subtitleFont = liquidGlassSubtitleFont
        let tableWidth = tableView.bounds.width > 0 ? tableView.bounds.width : bounds.width
        var availableWidth = max(1, tableWidth - 32)
        if item.image != nil {
            availableWidth = max(1, availableWidth - 44)
        }

        let titleHeight = titleFont.lineHeight
        let subtitleHeight = ((item.subtitle ?? "") as NSString).boundingRect(
            with: CGSize(width: availableWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: subtitleFont],
            context: nil
        ).height

        return max(44, ceil(titleHeight + subtitleHeight + 16))
    }
    
    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if itemSelectionHandler == nil {
            self.text = filteredResults[(indexPath as NSIndexPath).row].title
        } else {
            let index = indexPath.row
            itemSelectionHandler!(filteredResults, index)
        }
        
        clearResults()
    }
}

////////////////////////////////////////////////////////////////////////
// Search Text Field Theme

public struct SearchTextFieldTheme {
    public var cellHeight: CGFloat
    public var bgColor: UIColor
    public var borderColor: UIColor
    public var borderWidth : CGFloat = 0
    public var separatorColor: UIColor
    public var font: UIFont
    public var fontColor: UIColor
    public var subtitleFontColor: UIColor
    public var placeholderColor: UIColor?
    
    init(cellHeight: CGFloat, bgColor:UIColor, borderColor: UIColor, separatorColor: UIColor, font: UIFont, fontColor: UIColor, subtitleFontColor: UIColor? = nil) {
        self.cellHeight = cellHeight
        self.borderColor = borderColor
        self.separatorColor = separatorColor
        self.bgColor = bgColor
        self.font = font
        self.fontColor = fontColor
        self.subtitleFontColor = subtitleFontColor ?? fontColor
    }
    
    public static func lightTheme() -> SearchTextFieldTheme {
        return SearchTextFieldTheme(cellHeight: 30, bgColor: UIColor (red: 1, green: 1, blue: 1, alpha: 0.6), borderColor: UIColor (red: 0.9, green: 0.9, blue: 0.9, alpha: 1.0), separatorColor: UIColor.clear, font: UIFont.systemFont(ofSize: 10), fontColor: UIColor.black)
    }
    
    public static func darkTheme() -> SearchTextFieldTheme {
        return SearchTextFieldTheme(cellHeight: 30, bgColor: UIColor (red: 0.8, green: 0.8, blue: 0.8, alpha: 0.6), borderColor: UIColor (red: 0.7, green: 0.7, blue: 0.7, alpha: 1.0), separatorColor: UIColor.clear, font: UIFont.systemFont(ofSize: 10), fontColor: UIColor.white)
    }
}

////////////////////////////////////////////////////////////////////////
// Filter Item

open class SearchTextFieldItem {
    // Private vars
    fileprivate var attributedTitle: NSMutableAttributedString?
    fileprivate var attributedSubtitle: NSMutableAttributedString?
    
    // Public interface
    public var title: String
    public var subtitle: String?
    public var image: UIImage?
    
    public init(title: String, subtitle: String?, image: UIImage?) {
        self.title = title
        self.subtitle = subtitle
        self.image = image
    }
    
    public init(title: String, subtitle: String?) {
        self.title = title
        self.subtitle = subtitle
    }
    
    public init(title: String) {
        self.title = title
    }
}

public typealias SearchTextFieldItemHandler = (_ filteredResults: [SearchTextFieldItem], _ index: Int) -> Void
