import AppKit
import SwiftUI

@MainActor final class Selection: ObservableObject {
    let store: Store
    @Published var state = State()
    @Published var scope = 0
    @Published var query = ""
    @Published var selected = ""
    @Published var issue = ""
    @Published var status = ""
    @Published var disabled = false
    init(_ store: Store) {
        self.store = store
        reload()
        selected = store.all.first { $0.primary == 0 }?.id ?? ""
    }
    var list: [Save] {
        store.all.filter { s in
            let shown = scope == 1 || (scope == 0 ? s.featured : state.installed[s.id] != nil)
            return shown && s.matches(query)
        }
    }
    var item: Save? { list.first { $0.id == selected } ?? list.first }
    func reload() {
        do {
            state = try store.state()
            issue = ""
            disabled = false
        } catch {
            disabled = true
            issue = error.localizedDescription
            state = State()
        }
    }
    func choose(_ s: Save, _ into: Choice) {
        status = ""
        do {
            try store.put(s,in:into)
            reload()
            status = "Готово. Слот \(into.index+1): «\(s.name)»."
        } catch {
            reload()
            issue = error.localizedDescription
        }
    }
    func play() {
        do {
            try store.play()
            status = "В игре: Пауза → Игра → Загрузить."
            state.busy = true
        } catch {
            reload()
            issue = error.localizedDescription
        }
    }
}

private let sea = Color(red:0.36,green:0.88,blue:0.80)
private let quiet = Color(white:0.73)
private let bg = Color(red:0.078,green:0.088,blue:0.11)
private let rail = Color(red:0.103,green:0.118,blue:0.138)

private struct ImportStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:14,weight:.semibold)).foregroundStyle(Color.black.opacity(0.88))
            .frame(maxWidth:.infinity).padding(.vertical,10)
            .background(RoundedRectangle(cornerRadius:10).fill(sea.opacity(configuration.isPressed ? 0.7 : 1)))
            .contentShape(Rectangle())
    }
}

struct LibraryView: View {
    @ObservedObject var model: Selection
    @FocusState private var search: Bool
    private func entry(_ s: Save, picked: Bool) -> some View {
        let slot = model.state.installed[s.id]
        return Button {
            model.selected = s.id
            model.status = ""
            if !model.disabled { model.issue = "" }
        } label: {
            HStack(spacing:10) {
                Text(s.progress).font(.system(size:14,weight:.semibold,design:.rounded))
                    .monospacedDigit().foregroundColor(picked ? sea : .white).lineLimit(1)
                    .minimumScaleFactor(0.78).frame(width:64,alignment:.trailing)
                VStack(alignment:.leading,spacing:4) {
                    Text(s.short).font(.system(size:14,weight:.medium)).lineLimit(1).foregroundStyle(.white)
                    Text(s.featured ? s.about : s.group + " · " + s.stamp)
                        .font(.system(size:12)).foregroundStyle(quiet).lineLimit(1)
                }.frame(maxWidth:.infinity,alignment:.leading)
                if let slot {
                    Text("№ \(slot+1)").monospacedDigit().foregroundStyle(sea)
                        .font(.system(size:12,weight:.semibold)).help("Слот Plus")
                } else if s.name.hasPrefix("(") {
                    Text("Авто").font(.system(size:11)).foregroundStyle(quiet)
                }
            }
            .padding(.horizontal,11).padding(.vertical,10)
            .background(RoundedRectangle(cornerRadius:9).fill(picked ? sea.opacity(0.13) : .clear))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(s.progress + " " + s.name)
    }
    private var sidebar: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Image(systemName:"magnifyingglass").foregroundStyle(quiet)
                TextField("Миссия, процент или глава", text:$model.query)
                    .textFieldStyle(.plain).font(.system(size:14)).focused($search)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain)
                }
            }.padding(10).background(.white.opacity(0.065),in:RoundedRectangle(cornerRadius:9))
            Picker("Список",selection:$model.scope) {
                Text("Этапы · \(model.store.all.filter(\.featured).count)").tag(0)
                Text("Все · \(model.store.all.count)").tag(1)
                Text("В игре · \(model.state.installed.count)").tag(2)
            }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:.infinity)
            let current = model.item?.id
            let found = model.list
            let pinned = found.filter { model.state.installed[$0.id] != nil }
            if found.isEmpty {
                VStack(spacing:10) {
                    Text("Нет совпадений").font(.headline)
                    Button("Показать все сохранения") { model.query = ""; model.scope = 1 }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:2) {
                            if model.scope == 0 && model.query.isEmpty && !pinned.isEmpty {
                                Text("Уже в игре").font(.system(size:12,weight:.medium)).foregroundStyle(quiet)
                                    .padding(.leading,13).padding(.vertical,5)
                                ForEach(pinned) { s in entry(s,picked:current == s.id).id(s.id) }
                                Divider().padding(.vertical,5)
                                Text("Другие этапы").font(.system(size:12,weight:.medium)).foregroundStyle(quiet)
                                    .padding(.leading,13).padding(.vertical,5)
                                ForEach(found.filter { model.state.installed[$0.id] == nil }) { s in
                                    entry(s,picked:current == s.id).id(s.id)
                                }
                            } else {
                                ForEach(found) { s in entry(s,picked:current == s.id).id(s.id) }
                            }
                        }.padding(.trailing,4)
                    }.onChange(of:model.scope) { _,_ in
                        model.status = ""
                        if let pick = model.item { reader.scrollTo(pick.id,anchor:.center) }
                    }.onChange(of:model.query) { _,_ in
                        model.status = ""
                        if let pick = model.item { reader.scrollTo(pick.id,anchor:.top) }
                    }
                }
            }
        }.padding(.horizontal,15).padding(.top,16).padding(.bottom,10)
            .frame(minWidth:375,idealWidth:425,maxWidth:510,maxHeight:.infinity).background(rail)
    }
    private func property(_ field: String, _ value: String) -> some View {
        HStack(alignment:.firstTextBaseline) {
            Text(field).foregroundStyle(quiet)
            Spacer()
            Text(value).multilineTextAlignment(.trailing).fontWeight(.medium)
        }.font(.system(size:13))
    }
    @ViewBuilder private func action(_ s: Save) -> some View {
        if let slot = model.state.installed[s.id] {
            Label("Уже в игре · слот \(slot+1)",systemImage:"checkmark.circle.fill")
                .font(.system(size:15,weight:.semibold)).foregroundStyle(sea)
            Text("Пауза → Игра → Загрузить").font(.system(size:14,weight:.medium))
            Text("Если названия совпадают, выбирай по дате сохранения.").foregroundStyle(quiet)
        } else if model.state.busy {
            Label("Игра или панель открыта",systemImage:"lock.fill").font(.headline)
            Text("Закрой WinMac Plus и обнови список, чтобы добавить копию.").foregroundStyle(quiet)
        } else if let choice = model.state.choice, !model.disabled {
            if let old = model.store.all.first(where: { $0.id == choice.previous }) {
                Text("В слоте \(choice.index+1) сейчас копия «\(old.short)». Новый выбор заменит только её.")
            } else {
                Text("Копия займёт свободный ручной слот. Автосохранение останется на месте.")
            }
            Button {
                model.choose(s,choice)
            } label: {
                Text((choice.previous == nil ? "Добавить в слот " : "Сменить в слоте ") + String(choice.index+1))
                    .fontWeight(.semibold).frame(maxWidth:.infinity)
            }.buttonStyle(ImportStyle())
            Text("Перед сменой создаётся резервная копия. Если ты сам сохранишься в этот слот, библиотека его больше не тронет.")
                .font(.system(size:12)).foregroundStyle(quiet)
        } else if !model.disabled {
            Text("Нет свободного сменного слота. Освободи один из ручных слотов 6–15 в игре.").foregroundStyle(.orange)
        }
    }
    private func details(_ s: Save) -> some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(alignment:.firstTextBaseline) {
                Text(s.progress).font(.system(size:27,weight:.bold,design:.rounded)).foregroundStyle(sea)
                Spacer()
                if let link = URL(string:s.url) {
                    Link(destination:link) { Label("VGTimes",systemImage:"arrow.up.right").labelStyle(.titleAndIcon) }
                        .foregroundStyle(quiet).help("Открыть описание автора в браузере")
                }
            }
            Text(s.name).font(.system(size:22,weight:.semibold)).fixedSize(horizontal:false,vertical:true)
            Text(s.about).font(.system(size:14)).foregroundStyle(Color(white:0.85))
            Divider()
            property("Сохранено",s.stamp)
            if !Calendar.current.isDate(Date(timeIntervalSince1970:Double(s.saved)),
                                        inSameDayAs:Date(timeIntervalSince1970:Double(s.mtime))) {
                property("Дата файла",s.fileStamp)
            }
            property("Подборка", s.group)
            Text(s.note.isEmpty ? "Процент указан автором сохранения." : s.note)
                .fixedSize(horizontal:false,vertical:true).font(.system(size:12)).foregroundStyle(quiet)
            Spacer(minLength:6)
            VStack(alignment:.leading,spacing:10) { action(s) }
                .fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:.leading).padding(16)
                .background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:13))
        }.padding(.horizontal,24).padding(.vertical,21).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"tray.full.fill").font(.system(size:22)).foregroundStyle(sea)
                Text("Сохранения").font(.system(size:21,weight:.bold))
                Text("WinMac Plus").font(.system(size:14,weight:.medium)).foregroundStyle(quiet)
                Spacer()
                Button {
                    model.reload()
                } label: { Label("Обновить",systemImage:"arrow.clockwise") }
                    .buttonStyle(.plain).keyboardShortcut("r",modifiers:.command)
                Button { model.play() } label: { Label("Запустить Plus",systemImage:"play.fill") }
                    .disabled(model.state.busy || model.disabled).controlSize(.large)
            }.padding(.horizontal,20).frame(height:64)
            Divider()
            HStack(spacing:0) {
                sidebar
                Divider()
                if let s = model.item {
                    GeometryReader { geo in
                        ScrollView { details(s).frame(minHeight:geo.size.height) }
                            .id(s.id)
                    }.frame(minWidth:360)
                } else {
                    Text("Выбери сохранение").foregroundStyle(quiet).frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            }
            Divider()
            HStack(spacing:9) {
                if !model.issue.isEmpty {
                    Label(model.issue,systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                } else if !model.status.isEmpty {
                    Label(model.status,systemImage:"checkmark.circle").foregroundStyle(sea)
                } else {
                    Label(model.state.busy ? "Только просмотр: WinMac открыт." : "Автосохранение и личные слоты защищены.",systemImage:"lock")
                }
                Spacer()
                Button("Резервные копии") { NSWorkspace.shared.open(model.store.backups) }.buttonStyle(.link)
            }.font(.system(size:12)).foregroundStyle(quiet).padding(.horizontal,18).frame(minHeight:38)
        }.frame(minWidth:810,minHeight:600).background(bg).preferredColorScheme(.dark)
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in model.reload() }
    }
}

@MainActor final class LibraryDelegate: NSObject, NSApplicationDelegate {
    let model: Selection
    var window: NSWindow?
    init(_ store: Store) { model = Selection(store); super.init() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let main = NSMenu()
        for (title, commands) in [
            ("Сохранения",[("Закрыть библиотеку", "terminate:", "q")]),
            ("Правка",[("Вырезать","cut:","x"),("Скопировать","copy:","c"),("Вставить","paste:","v"),("Выбрать всё","selectAll:","a")]),
            ("Окно",[("Закрыть окно","performClose:","w"),("Свернуть","performMiniaturize:","m")])
        ] {
            let parent = NSMenuItem()
            let menu = NSMenu(title:title)
            for (t,sel,key) in commands { menu.addItem(withTitle:t,action:NSSelectorFromString(sel),keyEquivalent:key) }
            main.addItem(parent)
            parent.submenu=menu
        }
        NSApp.mainMenu = main
        let w = NSWindow(contentRect:NSRect(x:0,y:0,width:878,height:640),
                         styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        w.title="Сохранения · WinMac Plus"
        w.appearance=NSAppearance(named:.darkAqua)
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed=false
        let host=NSHostingView(rootView:LibraryView(model:model))
        host.sizingOptions=[]
        w.contentView=host
        w.contentMinSize=NSSize(width:810,height:600)
        w.center()
        window=w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
}

@main enum LibraryApp {
    @MainActor static func main() {
        umask(0o077)
        let args = Array(CommandLine.arguments.dropFirst())
        do {
            #if QA
            try Tests.run()
            return
            #else
            let store = try Store.local()
            if args == ["--check"] { try store.check();return }
            let app=NSApplication.shared
            let delegate=LibraryDelegate(store)
            app.setActivationPolicy(.regular)
            app.delegate=delegate
            withExtendedLifetime(delegate) { app.run() }
            #endif
        } catch {
            fputs(error.localizedDescription+"\n",stderr)
            #if !QA
            if args.isEmpty {
                let app = NSApplication.shared
                app.setActivationPolicy(.regular)
                let alert = NSAlert()
                alert.messageText = "Не удалось открыть библиотеку"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
            #endif
            exit(1)
        }
    }
}
