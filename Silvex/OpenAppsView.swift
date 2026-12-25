// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// Shown after Play when there are apps the player can quit.
struct OpenAppsPanel: View {
    @ObservedObject var store: Store
    private var chosen:[OpenApp] { store.openApps.filter { store.appsToQuit.contains($0.id) } }
    private func icon(_ app:OpenApp) -> NSImage? { store.isPreview ? nil : NSRunningApplication(processIdentifier:app.id)?.icon }
    private func row(_ app:OpenApp) -> some View {
        Toggle(isOn:Binding(get:{store.appsToQuit.contains(app.id)},set:{ if $0 { store.appsToQuit.insert(app.id) } else { store.appsToQuit.remove(app.id) } })) {
            HStack(spacing:11) {
                if let image = icon(app) { Image(nsImage:image).resizable().frame(width:30,height:30) }
                else { Image(systemName:app.browser ? "globe" : "app.fill").font(.system(size:20)).foregroundStyle(Color.accentBlue).frame(width:30,height:30) }
                Text(verbatim:app.name).font(.system(size:14,weight:.medium)).lineLimit(1)
                Spacer(minLength:12)
                Text(tr:OpenApp.size(app.bytes)).font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft)
            }.padding(.leading,6).contentShape(Rectangle())
        }.toggleStyle(.checkbox).padding(.vertical,7)
    }
    private func group(_ apps:[OpenApp], title:String, bulk:Bool) -> some View {
        let ids = Set(apps.map(\.id))
        let all = ids.isSubset(of:store.appsToQuit)
        return VStack(alignment:.leading,spacing:0) {
            HStack {
                Text(tr:title).font(.system(size:13,weight:.semibold))
                Text(verbatim:String(apps.count)).font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft)
                Spacer()
                if bulk {
                    Button(tr(all ? "Deselect All" : "Select All")) {
                        if all { store.appsToQuit.subtract(ids) }
                        else { store.appsToQuit.formUnion(ids) }
                    }.buttonStyle(.plain).foregroundStyle(Color.accentBlue).font(.system(size:13,weight:.medium))
                }
            }.padding(.vertical,9)
            Hairline()
            ForEach(apps) { app in row(app); Hairline().opacity(0.7) }
        }
    }
    var body: some View {
        let total = chosen.reduce(0) { $0 + $1.bytes }
        let desktop = store.openApps.filter { !$0.background }
        let background = store.openApps.filter(\.background)
        let headings = (desktop.isEmpty || background.isEmpty) ? 1 : 2
        VStack(alignment:.leading,spacing:0) {
            HStack(alignment:.firstTextBaseline) {
                Text(tr:"Close other apps first?").font(.system(size:22,weight:.bold))
                Spacer(minLength:8)
                if !chosen.isEmpty {
                    Text(tr:"\(OpenApp.size(total)) selected").monospacedDigit().foregroundStyle(Color.soft).font(.system(size:13))
                }
            }
            Text(tr:"Silvex quits selected apps and reopens them when you finish playing.")
                .font(.system(size:13)).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true).padding(.top,8).padding(.bottom,8)
            ScrollView {
                VStack(spacing:0) {
                    if !desktop.isEmpty { group(desktop,title:"Desktop apps",bulk:true) }
                    if !background.isEmpty { group(background,title:"Menu bar and background apps",bulk:false) }
                }
            }.frame(height:min(335,CGFloat(store.openApps.count*45 + headings*36))).disabled(store.quitting)
            Text(tr:store.quitNote.isEmpty ? "Each app can still ask you to save your work." : store.quitNote).font(.system(size:12))
                .foregroundStyle(store.quitNote.isEmpty ? Color.soft : Color.paper).fixedSize(horizontal:false,vertical:true).padding(.top,12)
            Toggle(tr("Show this before I play"),isOn:Binding(get:{store.library.options.appWarning != false},set:{store.library.options.appWarning = $0 ? nil : false}))
                .toggleStyle(.checkbox).font(.system(size:12)).padding(.top,10)
            HStack(spacing:10) {
                Button(tr("Cancel")) { store.closeApps(.cancel) }.glassButton().keyboardShortcut(.cancelAction)
                Spacer(minLength:0)
                if chosen.isEmpty {
                    Button(tr("Play")) { store.closeApps(.play) }.glassButton(blue:true).keyboardShortcut(.defaultAction)
                } else {
                    Button(tr("Play Anyway")) { store.closeApps(.play) }.glassButton()
                    Button(tr(store.quitting ? "Closing…" : chosen.count == 1 ? "Quit 1 App and Play" : "Quit \(chosen.count) Apps and Play")) { store.closeApps(.quit) }
                        .glassButton(blue:true).keyboardShortcut(.defaultAction)
                }
            }.disabled(store.quitting).padding(.top,20)
        }.padding(26).frame(width:500).background(Color.ground).foregroundStyle(Color.paper).environment(\.colorScheme,.dark).tint(Color.signal)
    }
}
