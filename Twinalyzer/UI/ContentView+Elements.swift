/*
 
 ContentView+Elements.swift - Streamlined
 Twinalyzer
 
 George Babichev
 
 */

import SwiftUI
import AppKit
import QuickLookUI

extension ContentView {
    
    // MARK: - Quick Look Support
    final class QuickLookPreview: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
        static let shared = QuickLookPreview()
        private var items: [NSURL] = []
        
        func show(urls: [URL]) {
            items = urls.map { $0 as NSURL }
            guard let panel = QLPreviewPanel.shared() else { return }
            panel.dataSource = self
            panel.delegate  = self
            if !panel.isVisible { panel.makeKeyAndOrderFront(nil) }
            panel.reloadData()
            panel.currentPreviewItemIndex = 0
        }
        
        // QLPreviewPanelDataSource
        func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { items.count }
        func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { items[index] }
    }
    
    @MainActor
    private func openInQuickLook(at path: String) {
        // If we know the currently selected row, provide both images to Quick Look
        // so the user can use arrow keys to move between them.
        if let row = selectedRow {
            let refURL = URL(fileURLWithPath: row.reference)
            let matchURL = URL(fileURLWithPath: row.similar)
            let fm = FileManager.default
            let hasRef = fm.fileExists(atPath: refURL.path)
            let hasMatch = fm.fileExists(atPath: matchURL.path)
            var urls: [URL] = []

            if path == refURL.path {
                if hasRef { urls.append(refURL) }
                if hasMatch { urls.append(matchURL) }
            } else if path == matchURL.path {
                if hasMatch { urls.append(matchURL) }
                if hasRef { urls.append(refURL) }
            } else {
                // Fallback if the path doesn't match the current row (shouldn't happen)
                if fm.fileExists(atPath: path) { urls = [URL(fileURLWithPath: path)] }
            }

            guard !urls.isEmpty else { return }
            QuickLookPreview.shared.show(urls: urls)
            return
        }

        // Fallback: just preview the single item
        guard FileManager.default.fileExists(atPath: path) else { return }
        QuickLookPreview.shared.show(urls: [URL(fileURLWithPath: path)])
    }
    
    // MARK: - Processing View
    var processingView: some View {
        VStack(spacing: 16) {
            // Header icon and title
            VStack(spacing: 6) {
                Image(systemName: vm.isDeleting ? "trash.circle.fill" : (vm.isDiscoveringFolders ? "folder.badge.gearshape" : "magnifyingglass.circle.fill"))
                    .font(.system(size: 40))
                    .foregroundStyle(.blue.gradient)
                Text(vm.isDeleting ? "Moving Items to Trash" : (vm.isDiscoveringFolders ? "Discovering Folders" : "Analyzing Images"))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            if vm.isDeleting {
                ProgressView()
                    .frame(width: columnWidth)
                Text("Please wait while the selected items are moved.")
                    .foregroundStyle(.secondary)
            } else if vm.isDiscoveringFolders {
                ProgressView()
                    .frame(width: columnWidth)
            } else if vm.isProcessing {
                if let p = vm.processingProgress {
                    ProgressView(value: p)
                        .frame(width: columnWidth)
                    HStack(spacing: 4) {
                        Text("Step \(DisplayHelpers.currentStepNumber(vm.processingStepName))/2")
                            .foregroundStyle(.secondary)
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text(vm.processingStepName)
                            .foregroundStyle(.secondary)
                        Text(DisplayHelpers.formatProcessingProgress(p))
                            .foregroundStyle(.secondary)
                        if let eta = vm.processingETA, eta > 5 {
                            Text("·")
                                .foregroundStyle(.secondary)
                            Text(DisplayHelpers.formatETA(eta))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let cacheStatus = vm.enhancedScanReuseStatus {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(cacheStatus.unchangedImages.formatted()) unchanged images reused")
                            Text("\(cacheStatus.newOrModifiedImages.formatted()) new or modified images")
                            Text("\(cacheStatus.requiredComparisons.formatted()) new comparisons required")
                        }
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: columnWidth, alignment: .center)
                        .padding(.top, 4)
                    }
                } else {
                    ProgressView()
                        .frame(width: columnWidth)
                    Text("Preparing analysis...")
                        .foregroundStyle(.secondary)
                }
            }

            processingFolderList
                .frame(width: columnWidth)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
    
    var processingFolderList: some View {
        VStack(spacing: 6) {
            // Section header
            HStack(spacing: 6) {
                Image(systemName: vm.isDeleting ? "trash" : (vm.isDiscoveringFolders ? "folder.badge.gearshape" : "line.3.horizontal"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(vm.isDeleting ? "Moving Folders" : (vm.isDiscoveringFolders ? "Scanning Parent Folders" : "Processing Folders"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .center)

            if vm.allFoldersBeingProcessed.isEmpty {
                Text("No folders selected.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ScrollViewReader { proxy in
                    VStack(spacing: 6) {
                        // Top chevron — only when not at top
                        if !atTop {
                            Button {
                                withAnimation(.easeInOut) { proxy.scrollTo("topSentinel", anchor: .top) }
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }

                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(alignment: .center, spacing: 2) {
                                // Top sentinel flips atTop as you scroll away/return
                                Color.clear
                                    .frame(height: 1)
                                    .id("topSentinel")
                                    .onAppear { atTop = true }
                                    .onDisappear { atTop = false }

                                ForEach(Array(vm.allFoldersBeingProcessed.enumerated()), id: \.offset) { index, url in
                                    HStack(spacing: 8) {
                                        Text("\(index + 1)")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.tertiary)
                                            .monospacedDigit()
                                            .frame(width: 22)

                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.blue.opacity(0.7))

                                        Text(DisplayHelpers.shortDisplayPath(for: url.path))
                                            .font(.body)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(.secondary.opacity(0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                }

                                // Bottom sentinel flips atBottom at end
                                Color.clear
                                    .frame(height: 1)
                                    .id("bottomSentinel")
                                    .onAppear { atBottom = true }
                                    .onDisappear { atBottom = false }
                            }
                            .padding(.vertical, 8)
                        }
                        .frame(width: columnWidth, height: viewportHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                        // Bottom chevron — only when not at bottom
                        if !atBottom {
                            Button {
                                withAnimation(.easeInOut) { proxy.scrollTo("bottomSentinel", anchor: .bottom) }
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
    }
    
    // MARK: - Sidebar Content
    var sidebarContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !vm.discoveredLeafFolders.isEmpty {
                SidebarHoverList(vm: vm)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                    
                    Text("Drop folders here to start!")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    
                    Button("Open Folder") {
                        selectFolders()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Folders")
        .frame(minWidth: 250, idealWidth: 300)
    }
    
    // MARK: - Detail Split View
    var detailSplitView: some View {
        VSplitView {
            previewPanel
                .frame(minHeight: 200)
            
            duplicatesFolderPanel
        }
    }
    
    // MARK: - Cross-Folder Duplicates Panel
    var duplicatesFolderPanel: some View {
        DuplicatesFolderPanel(vm: vm)
    }

private struct DuplicatesFolderPanel: View {
    @ObservedObject var vm: AppViewModel
    @State private var isMinimized: Bool = false

    var body: some View {
        // Use a VStack that can collapse its content while keeping a small header visible
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Text("Cross-Folder Duplicates")
                    .font(.headline).fontWeight(.semibold)
                Spacer()
                if !vm.orderedCrossFolderPairsStatic.isEmpty && !isMinimized {
                    Text("\(vm.orderedCrossFolderPairsStatic.count) relationship\(vm.orderedCrossFolderPairsStatic.count == 1 ? "" : "s")")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                }
                Button {
                    vm.requestMatchedFolderDeletion()
                } label: {
                    Image(systemName: "folder.badge.minus")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.plain)
                .disabled(vm.isAnyOperationRunning || vm.matchedFolderDeletionParentOptions.isEmpty)
                .help("Choose a parent folder and preview matched subfolders to move to Trash")
                Button(action: { withAnimation(.easeInOut) { isMinimized.toggle() } }) {
                    Image(systemName: isMinimized ? "chevron.up" : "chevron.down")
                        .padding(.trailing, 10)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(isMinimized ? "Expand" : "Minimize")
                }
                .buttonStyle(.plain)
                .help(isMinimized ? "Expand" : "Minimize")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)

            // Content (collapsible)
            Group {
                let pairs = vm.orderedCrossFolderPairsStatic
                if isMinimized {
                    // Empty, but keep a thin spacer to avoid zero-height flicker
                    Spacer(minLength: 0)
                } else {
                    if pairs.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "folder.badge.questionmark")
                                .font(.system(size: 24))
                                .foregroundStyle(.secondary)
                            Text("No cross-folder duplicate relationships found.")
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                            Text("Run an analysis to discover duplicates between different folders.")
                                .foregroundStyle(.tertiary)
                                .font(.caption)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 8)
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 8) {
                                ForEach(pairs) { pair in
                                    VStack(alignment: .leading, spacing: 2) {
                                        // Combined button to open both folders
                                        HStack(spacing: 8) {
                                            Button {
                                                vm.openFoldersInFinder([pair.reference, pair.match])
                                            } label: {
                                                HStack(spacing: 4) {
                                                    Image(systemName: "arrow.up.forward")
                                                        .font(.system(size: 12))
                                                    Text("Open Both Folders")
                                                        .font(.system(size: 12, weight: .medium))
                                                }
                                            }
                                            //.buttonStyle(.borderedProminent)
                                            .controlSize(.small)
                                            .help("Open both folders in Finder")

                                            Spacer(minLength: 8)

                                            // Strength badge
                                            Text("×\(pair.count)")
                                                .font(.system(size: 11))
                                                .foregroundStyle(.tertiary)
                                        }

                                        // Reference name (compact)
                                        HStack(spacing: 6) {
                                            Image(systemName: "folder")
                                                .foregroundStyle(.secondary)
                                            Text(vm.folderDisplayNamesStatic[pair.reference] ?? pair.reference)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                            Spacer()
                                        }
                                        .padding(.leading, 16)

                                        // Match name (compact)
                                        HStack(spacing: 6) {
                                            Image(systemName: "folder.fill")
                                                .foregroundStyle(.tertiary)
                                            Text(vm.folderDisplayNamesStatic[pair.match] ?? pair.match)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                            Spacer()
                                        }
                                        .padding(.leading, 16)
                                    }
                                    Divider()
                                        .contentShape(Rectangle())
                                        .padding(.vertical, 2)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                        .transaction { $0.disablesAnimations = true }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: isMinimized ? 0 : .infinity)
            .clipped()
        }
        // When minimized, suggest a compact height to the split view
        .frame(minHeight: isMinimized ? 32 : 150, idealHeight: isMinimized ? 36 : 200)
        .animation(.easeInOut(duration: 0.2), value: isMinimized)
    }
}

struct MatchedFolderDeletionSheet: View {
    @ObservedObject var vm: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedParentPath = ""

    private var options: [AppViewModel.MatchedFolderDeletionParentOption] {
        vm.matchedFolderDeletionParentOptions
    }

    private var selectedOption: AppViewModel.MatchedFolderDeletionParentOption? {
        options.first { $0.path == selectedParentPath } ?? options.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "folder.badge.minus")
                    .font(.system(size: 28))
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Delete Matched Subfolders")
                        .font(.title2.weight(.semibold))
                    Text("Choose which parent folder Twinalyzer may delete from.")
                        .foregroundStyle(.secondary)
                }
            }

            Picker("Delete from", selection: $selectedParentPath) {
                ForEach(options) { option in
                    Text("\(option.displayName) — \(option.candidates.count) folder\(option.candidates.count == 1 ? "" : "s")")
                        .tag(option.path)
                }
            }

            if let option = selectedOption {
                VStack(alignment: .leading, spacing: 4) {
                    Text(option.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Text(option.usesInternalMatches
                         ? "These matched folders are inside the same parent. The reference folder is kept and its match folder is included."
                         : "Only subfolders below this parent with matches outside this parent are included. Internal matches are ignored.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                GroupBox("Folders that will be moved to Trash") {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(option.candidates) { candidate in
                                HStack(spacing: 10) {
                                    Image(systemName: "folder.fill")
                                        .foregroundStyle(.secondary)
                                    Text(candidate.relativePath)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer()
                                    Text("×\(candidate.matchCount)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                if candidate.id != option.candidates.last?.id {
                                    Divider()
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(minHeight: 180, maxHeight: 300)
                }
            } else {
                ContentUnavailableView(
                    "No Deletion Candidates",
                    systemImage: "folder.badge.questionmark",
                    description: Text("No selected parent contains matched folders that can be deleted.")
                )
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(vm.isAnyOperationRunning)
                Spacer()
                Button(role: .destructive) {
                    guard let option = selectedOption else { return }
                    vm.deleteMatchedFolders(underParentPath: option.path)
                } label: {
                    Text("Move \(selectedOption?.candidates.count ?? 0) Folder\((selectedOption?.candidates.count ?? 0) == 1 ? "" : "s") to Trash")
                }
                .disabled(selectedOption?.candidates.isEmpty != false || vm.isAnyOperationRunning)
            }
        }
        .padding(20)
        .frame(width: 620)
        .frame(minHeight: 430)
        .onAppear {
            if selectedParentPath.isEmpty {
                selectedParentPath = options.first?.path ?? ""
            }
        }
        .onChange(of: options) { _, newOptions in
            if !newOptions.contains(where: { $0.path == selectedParentPath }) {
                selectedParentPath = newOptions.first?.path ?? ""
            }
        }
        .alert(
            "Some Folders Could Not Be Deleted",
            isPresented: Binding(
                get: { vm.matchedFolderDeletionErrorMessage != nil },
                set: { if !$0 { vm.matchedFolderDeletionErrorMessage = nil } }
            )
        ) {
            Button("Close", role: .cancel) {
                vm.matchedFolderDeletionErrorMessage = nil
                dismiss()
            }
        } message: {
            Text(vm.matchedFolderDeletionErrorMessage ?? "Unknown error")
        }
    }
}
    
    // MARK: - Preview Panel
    var previewPanel: some View {
        GeometryReader { geometry in
            VStack {
                if let row = selectedRow, !vm.tableRows.isEmpty {
                    renderPreview(for: row, size: geometry.size)
                    Text("💡 Tip: Click a preview image to open in Preview. Click the path name to open the folder.")
                        .font(.footnote)
                        .padding(.bottom, 10)
                } else {
                    VStack(spacing: 8) {
                        let pendingCount = vm.selectedMatchesForDeletion.count + vm.selectedReferencesForDeletion.count
                        if pendingCount > 0 {
                            Text("\(pendingCount) item\(pendingCount == 1 ? "" : "s") selected")
                                .foregroundStyle(.secondary)
                            Text("Press Delete or use toolbar button to apply pending deletions")
                                .foregroundStyle(.secondary)
                                .font(.footnote)
                        } else {
                            Text(vm.comparisonResults.isEmpty ? "Run an analysis to see results here." : "Select a row to preview")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }
    
    // MARK: - Preview Image Content
    func renderPreview(for row: TableRow, size: CGSize) -> some View {
        // Calculate layout dimensions based on available space
        let spacing: CGFloat = 20
        let inset: CGFloat = 16
        let twoColumnWidth = max(0, size.width - spacing - inset * 2)
        let singleColumn = twoColumnWidth / 2
        let maxDim = max(80, min(singleColumn - 40, size.height - 120))
        let refDir = URL(fileURLWithPath: row.reference).deletingLastPathComponent().path
        let matchDir = URL(fileURLWithPath: row.similar).deletingLastPathComponent().path
        let referenceMarkedForDeletion = vm.selectedReferencesForDeletion.contains(row.id)
        let matchMarkedForDeletion = vm.selectedMatchesForDeletion.contains(row.id)
        
        return VStack(spacing: 12) {
            HStack(alignment: .top, spacing: spacing) {
            // Left side: Reference image
            VStack(spacing: 8) {
                Text("Reference" + (referenceMarkedForDeletion ? " (to delete)" : ""))
                    .font(.subheadline)
                    .fontWeight(.medium)

                HStack(spacing: 4) {
                    Button {
                        vm.openFolderInFinder(refDir)
                    } label: {
                        Label {
                            Text(row.referenceShort)
                                .font(.caption)
                                .lineLimit(2)
                                .truncationMode(.middle)
                                .multilineTextAlignment(.center)
                                .underline()
                        } icon: {
                            Image(systemName: "folder")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Reveal containing folder in Finder")
                }

                Button {
                    openInQuickLook(at: row.reference)
                } label: {
                    PreviewImage(path: row.reference, maxDimension: maxDim)
                        .frame(maxWidth: maxDim, maxHeight: maxDim)
                        .clipped()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open in Preview")

                Button("Mark Reference for Deletion") {
                    vm.selectReferenceDeletionSelection(forRowID: row.id)
                    tableSelection = Set([row.id])
                }
                .help("Mark this reference image for deletion; you can batch delete later")
                .controlSize(.small)
                .disabled(vm.isProcessing)

                Button("Delete Reference Folder") {
                    vm.deleteFolder(refDir)
                }
                .help("Delete reference folder")
                .controlSize(.small)
                .tint(.red)
                .disabled(vm.isProcessing)
            }
            .frame(maxWidth: max(100, singleColumn))
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(referenceMarkedForDeletion ? Color.red.opacity(0.14) : Color.clear)
            )

            // Right side: Match image
            VStack(spacing: 8) {
                Text("Match" + (matchMarkedForDeletion ? " (to delete)" : ""))
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                HStack(spacing: 4) {
                    Button {
                        vm.openFolderInFinder(matchDir)
                    } label: {
                        Label {
                            Text(row.similarShort)
                                .font(.caption)
                                .lineLimit(2)
                                .truncationMode(.middle)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(row.isCrossFolder ? .red : .black)
                                .underline()
                        } icon: {
                            Image(systemName: "folder")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Reveal containing folder in Finder")
                }

                Button {
                    openInQuickLook(at: row.similar)
                } label: {
                    PreviewImage(path: row.similar, maxDimension: maxDim)
                        .frame(maxWidth: maxDim, maxHeight: maxDim)
                        .clipped()
                        .contentShape(Rectangle())
                        .overlay(alignment: .topLeading) {
                            // Non-interactive badge so clicks still trigger Quick Look
                            Text(row.percentDisplay) // e.g. “97.2%”
                                .font(.caption2).fontDesign(.monospaced)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                                .shadow(radius: 1.5, y: 0.5)
                                .padding(6)
                                .allowsHitTesting(false)
                        }
                }
                .buttonStyle(.plain)
                .help("Open in Preview")

                Button("Mark Match for Deletion") {
                    vm.selectedMatchesForDeletion.insert(row.id)
                    tableSelection = Set([row.id])
                }
                .help("Mark this match image for deletion; you can batch delete later")
                .controlSize(.small)
                .disabled(vm.isProcessing)

                Button("Delete Match Folder") {
                    vm.deleteFolder(matchDir)
                }
                .help("Delete match folder")
                .controlSize(.small)
                .tint(.red)
                .disabled(vm.isProcessing)
            }
            .frame(maxWidth: max(100, singleColumn))
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(matchMarkedForDeletion ? Color.red.opacity(0.14) : Color.clear)
            )
            }
            // Combined button to open both folders
            HStack(spacing: 8) {
                Button {
                    vm.openFoldersInFinder([refDir, matchDir])
                } label: {
                    Label("Open Both Folders", systemImage: "arrow.up.forward")
                }
                //.buttonStyle(.borderedProminent)
                .controlSize(.small)
                .help("Open both folders in Finder")

                Button {
                    vm.markRowsAsKnownOK([row.id])
                } label: {
                    Label("Not a Match", systemImage: "checkmark.circle")
                }
                .controlSize(.small)
                .help("Mark this pair as OK so it won't be flagged again")
                .disabled(vm.isAnyOperationRunning)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
    
    // MARK: - Results Table Panel
    var macOS15Padding: CGFloat {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 15 ? 1 : 0
    }
    
    var tableView: some View {
        Table(displayedRows, selection: $tableSelection, sortOrder: $sortOrder) {
            
            // Row index column (narrow)
            TableColumn("#") { row in
                if let idx = displayedRows.firstIndex(where: { $0.id == row.id }) {
                    Text("\(idx + 1)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    Text("")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .width(36)
                        
            
            // Reference column with deletion checkbox
            TableColumn("Reference", value: \.referenceShortLower) { row in
                let crossedRef = vm.selectedReferencesForDeletion.contains(row.id)
                HStack(spacing: 8) {
                    // Deletion checkbox
                    Button(action: { toggleRowDeletion(row.id) }) {
                        Image(systemName: vm.selectedReferencesForDeletion.contains(row.id) ? "checkmark.square.fill" : "square")
                            .foregroundColor(vm.selectedReferencesForDeletion.contains(row.id) ? .blue : .secondary)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 20)
                    
                    // Reference path
                    Text(row.referenceShort)
                        .foregroundStyle(row.isCrossFolder ? .red : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .strikethrough(crossedRef)
                        .opacity(crossedRef ? 0.4 : 1.0)
                }
            }
            .width(min: 200, ideal: 250)
            
            // Match column
            TableColumn("Match", value: \.similarShortLower) { row in
                let crossedMatch = vm.selectedMatchesForDeletion.contains(row.id)
                Text(row.similarShort)
                    .foregroundStyle(row.isCrossFolder ? .red : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .strikethrough(crossedMatch)
                    .opacity(crossedMatch ? 0.4 : 1.0)
            }
            .width(min: 200, ideal: 250)
            
            // Cross-folder indicator column
            TableColumn("Cross-Folder", value: \.crossFolderText) { row in
                Text(row.crossFolderText)
                    .foregroundStyle(row.isCrossFolder ? .red : .secondary)
                    .font(.system(.body, design: .monospaced))
            }
            .width(90)
            
            // Similarity percentage column
            TableColumn("Similarity", value: \.percent) { row in
                Text(row.percentDisplay)
                    .font(.system(.body, design: .monospaced))
            }
            .width(80)
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if !ids.isEmpty {
                Button(ids.count > 1 ? "Mark \(ids.count) Pairs as Not a Match" : "Mark as Not a Match") {
                    vm.markRowsAsKnownOK(ids)
                }
                .disabled(vm.isAnyOperationRunning)
            }
        }
        .navigationTitle("Twinalyzer")
        .focused($isTableFocused)
        .id(vm.tableReloadToken)
        .transaction { $0.disablesAnimations = true }  // Prevent sort animations
        .padding(.top, macOS15Padding)
        .overlay {
            if vm.discoveredLeafFolders.isEmpty {
                ContentUnavailableView("No files",
                                       systemImage: "magnifyingglass",
                                       description: Text("Drop a folder or add files to begin."))
                .transition(.opacity)
            }
        }
        
    }
}

private struct SidebarHoverList: View {
    @ObservedObject var vm: AppViewModel
    @State private var hoveredLeafIdx: Int? = nil
    
    var body: some View {
        List {
            Section(
                header:
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Selected Folders")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        if vm.activeLeafFolders.count > 0 || vm.totalImageCount > 0 {
                            HStack(spacing: 10) {
                                Label("\(vm.activeLeafFolders.count)", systemImage: "folder")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                Label("\(vm.totalImageCount)", systemImage: "photo")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .padding(.bottom, 10)
            ) {
                // Human-friendly sort: first by parent folder name, then by folder name (numeric & case aware)
                let sortedLeaves = vm.activeLeafFolders.sorted { lhs, rhs in
                    let lp = lhs.deletingLastPathComponent().lastPathComponent
                    let ln = lhs.lastPathComponent
                    let rp = rhs.deletingLastPathComponent().lastPathComponent
                    let rn = rhs.lastPathComponent
                    let parentOrder = lp.localizedStandardCompare(rp)
                    if parentOrder == .orderedSame {
                        return ln.localizedStandardCompare(rn) == .orderedAscending
                    }
                    return parentOrder == .orderedAscending
                }
                
                ForEach(Array(sortedLeaves.enumerated()), id: \.offset) { idx, leafURL in
                    let parentName = leafURL.deletingLastPathComponent().lastPathComponent
                    let leafName = leafURL.lastPathComponent
                    let displayPath = "\(parentName)\\\(leafName)"
                    
                    HStack {
                        Image(systemName: "folder")
                            .imageScale(.medium)
                            .foregroundStyle(.secondary)
                        
                        Text(displayPath)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        
                        Spacer()
                        
                        if hoveredLeafIdx == idx && !vm.isProcessing {
                            Button {
                                vm.removeLeafFolder(leafURL)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .imageScale(.small)
                                    .foregroundStyle(.tertiary)
                                    .accessibilityLabel("Remove folder")
                            }
                            .buttonStyle(.borderless)
                            .transition(.opacity)
                        }
                    }
                    .padding(.vertical, 1)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        hoveredLeafIdx = inside ? idx : (hoveredLeafIdx == idx ? nil : hoveredLeafIdx)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .listSectionSeparator(.automatic)
        .listRowSeparator(.automatic)
    }
}

struct SettingsPanelPopover: View {
    @ObservedObject var vm: AppViewModel
    @FocusState private var textFieldFocused: Bool
    @State private var localSimilarity: Double = 0.8
    @State private var similarityDebounce: DispatchWorkItem?
    @State private var enhancedScanCacheSize: Int64?
    @State private var knownOKCount = 0
    @State private var showClearKnownOKConfirmation = false
    @State private var showResetDatabaseConfirmation = false
    @State private var resetDatabaseError: String?
    @State private var isResettingDatabase = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Ignored Folder Name")
                .bold()
            
            ZStack(alignment: .trailing) {
                TextField("Enter folder name to ignore", text: Binding(
                    get: { vm.ignoredFolderName },
                    set: { newValue in DispatchQueue.main.async { vm.ignoredFolderName = newValue } }
                ))
                .textFieldStyle(.plain)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )
                .overlay(
                    Capsule()
                        .stroke(textFieldFocused ? .blue : .clear, lineWidth: 1)
                )
                .focused($textFieldFocused)
                
                if !vm.ignoredFolderName.isEmpty {
                    Button {
                        DispatchQueue.main.async { vm.ignoredFolderName = "" }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .padding(.trailing, 8)
                    }
                    .buttonStyle(.plain)
                    .help("Clear ignored folder name")
                }
            }
            
            VStack(alignment: .leading, spacing: 5) {
                Toggle("Limit scan to selected folders only", isOn: $vm.scanTopLevelOnly)
                    .toggleStyle(.switch)
                Text("Will not scan for duplicates between folders. ")
                    .font(.footnote)
            }
            
            Divider()
            
            HStack {
                Text("Analysis Method")
                    .bold()
                Button(action: {}) {
                    Image(systemName: "info.circle").foregroundColor(.secondary).font(.caption)
                }
                .buttonStyle(.plain)
                .help("Enhanced Scan: AI-based analysis that can detect similar content even with different crops or lighting.\nAnything under ~66% produces lots of false positives. \n\nBasic Scan: Fast comparison using image fingerprints, good for exact duplicates.\nAnything under 80% produces lots of false positives.")
            }
            Picker("", selection: Binding(
                get: { vm.selectedAnalysisMode },
                set: { newValue in DispatchQueue.main.async { vm.selectedAnalysisMode = newValue } }
            )) {
                ForEach(AnalysisMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if vm.selectedAnalysisMode == .perceptualHash {
                let thresholdPercent = Int(round(vm.similarityThreshold * 100))
                scanAdviceCard(
                    thresholdPercent < 98
                    ? "Basic Scan is only effective at 98-100% matches. Your current threshold (\(thresholdPercent)%) will likely produce many false positives."
                    : "Basic Scan works best for near-exact duplicates in the 98-100% range."
                )
            } else {
                scanAdviceCard("First Enhanced Scan? Start at the lowest similarity you realistically expect to use (about 66-70% is usually practical). Raising it later reuses cached results; lowering it later requires another full comparison pass.")
            }
            
            Text("Similarity Threshold")
                .bold()
            Slider(
                value: $localSimilarity,
                in: 0.5...1.0,
                step: 0.01,
                onEditingChanged: { editing in
                    // When the user lets go, commit immediately
                    if !editing {
                        similarityDebounce?.cancel()
                        DispatchQueue.main.async { vm.similarityThreshold = localSimilarity }
                    }
                }
            )
            .onChange(of: localSimilarity) { _, newValue in
                // Debounce updates while the knob is moving to avoid recomputing heavy results on every tick
                similarityDebounce?.cancel()
                let work = DispatchWorkItem {
                    vm.similarityThreshold = newValue
                }
                similarityDebounce = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
            }
            .onAppear {
                // Initialize local slider state from the model
                localSimilarity = vm.similarityThreshold
            }
            Text(DisplayHelpers.formatSimilarityThreshold(vm.similarityThreshold))
                .font(.footnote)
                .foregroundStyle(.secondary)

            // Preset buttons
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach([0.70, 0.75, 0.80], id: \.self) { preset in
                        Button {
                            similarityDebounce?.cancel()
                            localSimilarity = preset
                            vm.similarityThreshold = preset
                        } label: {
                            Text("\(Int(preset * 100))")
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                HStack(spacing: 8) {
                    ForEach([0.85, 0.90, 0.95], id: \.self) { preset in
                        Button {
                            similarityDebounce?.cancel()
                            localSimilarity = preset
                            vm.similarityThreshold = preset
                        } label: {
                            Text("\(Int(preset * 100))")
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                HStack(spacing: 8) {
                    ForEach([0.98, 0.99, 1.00], id: \.self) { preset in
                        Button {
                            similarityDebounce?.cancel()
                            localSimilarity = preset
                            vm.similarityThreshold = preset
                        } label: {
                            Text("\(Int(preset * 100))")
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Enhanced Scan Cache")
                        .bold()
                    Spacer()
                    if let enhancedScanCacheSize {
                        Text(Self.formattedCacheSize(enhancedScanCacheSize))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    } else {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                Text("Stores Vision features and completed comparisons so unchanged images can be reused.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(role: .destructive) {
                    showResetDatabaseConfirmation = true
                } label: {
                    Label("Reset Database", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(vm.isAnyOperationRunning || isResettingDatabase || (enhancedScanCacheSize ?? 0) == 0)
                .help("Delete all cached Enhanced Scan features and completed comparisons")

                Divider().padding(.vertical, 4)

                HStack {
                    Text("Known OK Pairs")
                        .bold()
                    Spacer()
                    Text("\(knownOKCount)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Text("Pairs you marked as not a match. They won't be flagged again unless an image changes. Stored in this database, so Reset Database clears them too.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(role: .destructive) {
                    showClearKnownOKConfirmation = true
                } label: {
                    Label("Clear Known OK Pairs", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(vm.isAnyOperationRunning || knownOKCount == 0)
            }

        }
        .padding(20)
        .frame(width: 320)
        .task {
            await refreshCacheSize()
        }
        .confirmationDialog(
            "Reset Enhanced Scan Database?",
            isPresented: $showResetDatabaseConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset Database", role: .destructive) {
                resetDatabase()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Cached Vision features, completed scan results and all Known OK pairs will be deleted. Your original images will not be affected.")
        }
        .confirmationDialog(
            "Clear Known OK Pairs?",
            isPresented: $showClearKnownOKConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Known OK Pairs", role: .destructive) {
                clearKnownOKPairs()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Pairs you marked as not a match will be flagged again in future scans.")
        }
        .alert(
            "Could Not Reset Database",
            isPresented: Binding(
                get: { resetDatabaseError != nil },
                set: { if !$0 { resetDatabaseError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { resetDatabaseError = nil }
        } message: {
            Text(resetDatabaseError ?? "Unknown error")
        }
    }

    private static func formattedCacheSize(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "Empty" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func scanAdviceCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.red)
                .padding(.top, 1)

            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(width: 280, alignment: .leading)
        .background(Color.red.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.red.opacity(0.22), lineWidth: 1)
        }
    }

    private func refreshCacheSize() async {
        let size = await Task.detached(priority: .utility) {
            (try? EnhancedScanCache.cacheSizeInBytes()) ?? 0
        }.value
        guard !Task.isCancelled else { return }
        enhancedScanCacheSize = size
        let count = await Task.detached(priority: .utility) {
            (try? EnhancedScanCache.countKnownPairs()) ?? 0
        }.value
        knownOKCount = count
    }

    private func clearKnownOKPairs() {
        guard !vm.isAnyOperationRunning else { return }
        Task {
            await Task.detached(priority: .utility) {
                try? EnhancedScanCache.clearAllKnownPairs()
            }.value
            await refreshCacheSize()
        }
    }

    private func resetDatabase() {
        guard !vm.isAnyOperationRunning, !isResettingDatabase else { return }
        isResettingDatabase = true
        Task {
            let errorMessage = await Task.detached(priority: .utility) { () -> String? in
                do {
                    try EnhancedScanCache.resetDatabase()
                    return nil
                } catch {
                    return String(describing: error)
                }
            }.value

            isResettingDatabase = false
            if let errorMessage {
                resetDatabaseError = errorMessage
            }
            await refreshCacheSize()
        }
    }
}
