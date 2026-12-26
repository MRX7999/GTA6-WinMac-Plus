import AppKit
import SwiftUI

// All drafts live above the tabs. Changing pages never submits a command or
// discards a selection. Stat sliders are targets, not values read from a save.
private struct Draft {
    var money = "100000"
    var hero = 0
    var skills = Array(repeating: [100, 100, 100, 100], count: 2)
    var relation = 100
    var query = ""
    var group = ""
    var weapon = 0
    var rounds = "250"
    var carQuery = ""
    var carGroup = -1
    var car = 0
    var sit = true
    var noKey = true
}
private struct Proposal: Identifiable {
    let id = UUID()
    let title: String
    let hint: String
    let action: Action
    let args: [Int]
    let session: URL?
}
func inputNumber(_ input: String, in bounds: ClosedRange<Int>) -> Int? {
    let digits = input.filter { !$0.isWhitespace }
    guard !digits.isEmpty, digits.count <= 10, digits.utf8.allSatisfy({ (48...57).contains($0) }),
          let n = Int(digits), bounds.contains(n) else { return nil }
    return n
}
func filtered(_ catalogue: [Item], _ group: String, _ query: String) -> [Item] {
    let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
    return catalogue.filter { entry in
        (group.isEmpty || group == entry.group) &&
        terms.allSatisfy { entry.name.localizedCaseInsensitiveContains($0) || entry.group.localizedCaseInsensitiveContains($0) }
    }
}

private let ink = Color(red: 0.067, green: 0.076, blue: 0.095)
private let card = Color(red: 0.107, green: 0.124, blue: 0.151)
private let faint = Color.white.opacity(0.075)
private let label = Color(red: 0.686, green: 0.723, blue: 0.776)
private let mint = Color(red: 0.435, green: 0.91, blue: 0.762)
private let orange = Color(red: 1, green: 0.736, blue: 0.414)
private let pale = Color(red: 0.909, green: 0.925, blue: 0.95)

private struct TileButton: ButtonStyle {
    var primary = false
    var selected = false
    var height: CGFloat = 35
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(primary ? ink : selected ? mint : pale)
            .lineLimit(1).minimumScaleFactor(0.86)
            .padding(.horizontal, 7).frame(maxWidth: .infinity, minHeight: height)
            .background(primary ? mint : selected ? mint.opacity(0.13) : Color.white.opacity(0.089),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(selected ? mint.opacity(0.6) : .clear, lineWidth: 1))
            .opacity(enabled ? configuration.isPressed ? 0.67 : 1 : 0.43)
            .contentShape(Rectangle())
    }
}
private struct Slab<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(15).frame(maxWidth: .infinity, alignment: .leading)
            .background(card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}
private struct Level: View {
    let title: String
    @Binding var value: Int
    init(_ title: String, _ value: Binding<Int>) {
        self.title = title; self._value = value
    }
    var body: some View {
        HStack(spacing: 8) {
            Text(title).lineLimit(2).frame(width: 135, alignment: .leading)
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }),
                   in: 0...100, step: 1)
                .labelsHidden().accessibilityLabel(title)
            Text(verbatim: String(value)).monospacedDigit().fontWeight(.semibold)
                .frame(width: 27, alignment: .trailing)
            Stepper(title, value: $value, in: 0...100).labelsHidden().controlSize(.small)
        }.frame(minHeight: 26)
    }
}
private struct SwitchRow: View {
    let title: String
    let icon: String
    let on: Bool
    let send: (Bool) -> Void
    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: { send($0) })) {
            HStack(spacing: 9) {
                Image(systemName: icon).foregroundStyle(on ? mint : label).frame(width: 19)
                Text(title).foregroundStyle(pale)
                Spacer(minLength: 2)
            }
        }.toggleStyle(.switch).controlSize(.small).tint(mint)
    }
}
private struct SmallNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(label).lineSpacing(2)
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}
private struct Subhead: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(pale)
    }
}

@MainActor
struct PanelView: View {
    @ObservedObject var model: PanelModel
    @State private var draft = Draft()
    @State private var proposal: Proposal?
    static let tabs = ["Деньги", "Навыки", "Оружие", "Моды", "Транспорт"]
    private let icons = ["banknote", "slider.horizontal.3", "scope", "gamecontroller", "car.fill"]
    private let stats = ["Макс. здоровье", "Выносливость", "Выносливость в ближнем бою", "Концентрация"]
    private let names = ["Люсия", "Джейсон"]
    private let presets = [10_000, 100_000, 1_000_000, 10_000_000]
    private var conn: Color {
        switch model.phase {
        case .live: return mint
        case .failed: return .red
        case .finished, .idle: return label
        default: return orange
        }
    }
    private var playing: Bool { model.phase == .live && model.live.ready }
    private var amount: Int? { inputNumber(draft.money, in: 10_000...10_000_000) }
    private var ammo: Int? { inputNumber(draft.rounds, in: 1...9999) }
    private var groups: [String] {
        var set: Set<String> = []
        return model.items.map(\.group).filter { set.insert($0).inserted }
    }
    var body: some View {
        VStack(spacing: 0) {
            header
            nav
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    switch model.selectedPage {
                    case 1: skills
                    case 2: weapons
                    case 3: mods
                    case 4: transport
                    default: wallet
                    }
                }.padding(.horizontal, 16).padding(.vertical, 14)
            }.id(model.selectedPage).scrollBounceBehavior(.basedOnSize)
            footer
        }
        .font(.system(size: 13)).foregroundStyle(pale).background(ink)
        .tint(mint).environment(\.colorScheme, .dark)
        .alert(item: $proposal) { request in
            Alert(title: Text(request.title), message: Text(request.hint),
                  primaryButton: .default(Text("Подтвердить")) {
                      guard request.session == model.session && model.canSend else {
                          model.info = "Игра не готова. Запрос отменён."; return
                      }
                      model.send(request.action, request.args)
                  }, secondaryButton: .cancel(Text("Отмена")))
        }
    }
    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                Circle().fill(conn).frame(width: 8, height: 8)
                Text(model.phaseName).fontWeight(.semibold).lineLimit(1)
            }
            Spacer(minLength: 3)
            HStack(spacing: 5) {
                Image(systemName: "heart.fill").foregroundStyle(Color(red: 1, green: 0.515, blue: 0.587))
                Text(playing ? "\(model.live.hp)/\(model.live.cap)" : "···").monospacedDigit()
            }.help("Здоровье персонажа")
            HStack(spacing: 5) {
                Image(systemName: "star.fill").foregroundStyle(orange)
                Text(playing ? String(model.live.wanted) : "···").monospacedDigit()
            }.help("Уровень розыска")
            Divider().frame(height: 15)
            Button { model.pinned.toggle() } label: {
                Image(systemName: model.pinned ? "pin.fill" : "pin")
                    .foregroundStyle(model.pinned ? mint : label).frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).help(model.pinned ? "Не держать поверх окон" : "Закрепить поверх игры")
                .accessibilityLabel("Закрепить поверх игры")
        }.padding(.horizontal, 19).padding(.vertical, 10)
    }
    private var nav: some View {
        HStack(spacing: 3) {
            ForEach(Self.tabs.indices, id: \.self) { i in
                let chosen = model.selectedPage == i
                Button {
                    model.selectedPage = i
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: icons[i]).font(.system(size: 14, weight: .semibold))
                        Text(Self.tabs[i]).font(.system(size: 12, weight: .semibold))
                    }
                    .lineLimit(1).minimumScaleFactor(0.84)
                    .foregroundStyle(chosen ? mint : label)
                    .frame(maxWidth: .infinity, minHeight: 47)
                    .background(chosen ? mint.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).help("⌘\(i+1)  \(Self.tabs[i])")
                    .accessibilityLabel(Self.tabs[i])
                    .accessibilityAddTraits(chosen ? [.isSelected] : [])
            }
        }.padding(.horizontal, 14).padding(.bottom, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(faint).frame(height: 1) }
    }
    private var footer: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                if model.pending > 0 || (playing && model.live.busy > 0) || model.phase == .starting || model.phase == .checking {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: model.phase == .failed ? "exclamationmark.triangle" : "info.circle")
                        .foregroundStyle(conn)
                }
                Text(model.message).font(.system(size: 12.5, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading).lineSpacing(2)
                    .lineLimit(3).help(model.message).textSelection(.enabled)
                if model.retry {
                    Button("Запустить") { model.start() }
                        .buttonStyle(TileButton(primary: true, height: 32)).frame(width: 95)
                }
            }.frame(minHeight: 38)
            HStack(spacing: 10) {
                Menu {
                    Text(model.running ? "Графика при следующем запуске" : "Графика Plus · 16:9 + MetalFX FG")
                    ForEach(DisplayMode.allCases) { mode in
                        Button { model.choose(mode) } label: {
                            if model.mode == mode {
                                Label(mode.label + "   /   " + mode.detail, systemImage: "checkmark")
                            } else {
                                Text(mode.label + "   /   " + mode.detail)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "display")
                        Text((model.nextRun ? "Далее: " : "") + model.mode.label)
                            .lineLimit(1).minimumScaleFactor(0.83)
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(model.nextRun ? orange : mint)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help((model.currentMode ?? model.mode).detail + " · Fit 16:9 · MetalFX FG. Изменения применяются при запуске.")
                .accessibilityLabel("Графический профиль: " + model.mode.label)
                Spacer(minLength: 2)
                Button { NSWorkspace.shared.open(backups) } label: {
                    Image(systemName: "clock.arrow.circlepath").frame(width: 23, height: 20)
                }.help("Резервные копии Plus").accessibilityLabel("Резервные копии Plus")
                Button { NSWorkspace.shared.open(saves) } label: {
                    Image(systemName: "folder").frame(width: 23, height: 20)
                }.help("Сохранения Plus").accessibilityLabel("Сохранения Plus")
                Button { NSWorkspace.shared.open(model.lastLog ?? logs) } label: {
                    Image(systemName: "doc.text").frame(width: 23, height: 20)
                }.help("Журнал запуска").accessibilityLabel("Журнал запуска")
            }.buttonStyle(.plain).foregroundStyle(label)
        }.padding(.horizontal, 19).padding(.vertical, 11)
            .overlay(alignment: .top) { Rectangle().fill(faint).frame(height: 1) }
    }
    @ViewBuilder private var wallet: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label("Баланс в игре", systemImage: "wallet.pass").fontWeight(.medium)
                Spacer()
                Text("СЮЖЕТ  /  PLUS").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(0.6)
            }.foregroundStyle(mint)
            if playing && model.live.cash >= 0 {
                Text(verbatim: "$" + grouped(model.live.cash))
                    .font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.70).contentTransition(.numericText())
            } else {
                Text(playing ? "Баланс недоступен" : "Нет данных")
                    .font(.system(size: 25, weight: .semibold, design: .rounded)).frame(minHeight: 42)
            }
        }
        .padding(17).background(LinearGradient(colors: [Color(red: 0.088, green: 0.212, blue: 0.222), card],
                                              startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        Slab {
            Subhead("Сколько добавить")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(presets, id: \.self) { value in
                    Button { draft.money = String(value) } label: { Text(verbatim: "$" + grouped(value)) }
                        .buttonStyle(TileButton(selected: amount == value, height: 38))
                }
            }
            HStack(spacing: 8) {
                Text(verbatim: "$").fontWeight(.bold).foregroundStyle(mint)
                TextField("Сумма", text: $draft.money)
                    .textFieldStyle(.plain).font(.system(size: 17, weight: .medium, design: .rounded))
                    .monospacedDigit().accessibilityLabel("Сумма в игровых долларах")
                Stepper("Сумма", value: Binding(get: { amount ?? 10_000 }, set: { draft.money = String($0) }),
                        in: 10_000...10_000_000, step: 10_000).labelsHidden()
            }.padding(.horizontal, 12).frame(height: 42)
                .background(ink.opacity(0.84), in: RoundedRectangle(cornerRadius: 9))
            if amount == nil {
                Text("Введи целое число от 10 000 до 10 000 000.").font(.caption).foregroundStyle(orange)
            }
            Button {
                guard let n = amount else { return }
                if n >= 1_000_000 {
                    proposal = Proposal(title: "Добавить $\(grouped(n))?", hint: "Сумма прибавится к текущему балансу в сюжете Plus. Дождись ответа игры.",
                                        action: .cash, args: [n], session: model.session)
                } else { model.send(.cash, [n]) }
            } label: {
                Text(amount.map { "Добавить $" + grouped($0) } ?? "Добавить деньги")
            }.buttonStyle(TileButton(primary: true, height: 41)).disabled(!model.canSend || amount == nil)
            SmallNote("Это прибавка, не замена баланса. Крупные суммы поступают частями. Не меняй персонажа до подтверждения.")
        }
        SmallNote("Перед стартом Plus сохраняет резервную копию. Чтобы освободить курсор в игре, нажми ⌥ Esc.")
            .padding(.horizontal, 4)
    }
    @ViewBuilder private var skills: some View {
        Slab {
            Picker("Персонаж", selection: $draft.hero) {
                ForEach(names.indices, id: \.self) { n in Text(names[n]).tag(n) }
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
            SmallNote("Это новые значения, а не текущие уровни. Кнопка меняет сразу четыре навыка выбранного героя.")
            ForEach(stats.indices, id: \.self) { i in
                Level(stats[i], $draft.skills[draft.hero][i])
            }
            HStack(spacing: 9) {
                Button("Все по 100") { draft.skills[draft.hero] = [100,100,100,100] }
                    .buttonStyle(TileButton()).frame(width: 116)
                Button("Применить: " + names[draft.hero]) {
                    model.send(.stats, [draft.hero] + draft.skills[draft.hero])
                }.buttonStyle(TileButton(primary: true)).disabled(!model.canSend)
            }
        }
        Slab {
            Subhead("Люсия и Джейсон")
            Level("Отношения", $draft.relation)
            Button("Задать отношения: \(draft.relation) из 100") { model.send(.relationship, [draft.relation]) }
                .buttonStyle(TileButton()).disabled(!model.canSend)
        }
    }
    @ViewBuilder private var weapons: some View {
        let entries = filtered(model.items, draft.group, draft.query)
        let chosen = entries.first(where: { $0.id == draft.weapon }) ?? entries.first
        Slab {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(label)
                    TextField("Поиск", text: $draft.query).textFieldStyle(.plain)
                        .accessibilityLabel("Поиск оружия и снаряжения")
                    if !draft.query.isEmpty {
                        Button { draft.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Очистить поиск")
                    }
                }.padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 32)
                    .background(ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                Picker("Категория", selection: $draft.group) {
                    Text("Все категории").tag("")
                    ForEach(groups, id: \.self) { g in Text(g).tag(g) }
                }.labelsHidden().pickerStyle(.menu).frame(width: 157)
            }
            HStack {
                Text(chosen?.name ?? "Нет совпадений").fontWeight(.semibold).lineLimit(1)
                Spacer()
                Text("\(entries.count) из \(model.items.count)").foregroundStyle(label).monospacedDigit()
            }
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(entries) { item in
                        let active = item.id == chosen?.id
                        Button { draft.weapon = item.id } label: {
                            HStack(spacing: 7) {
                                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(active ? mint : label.opacity(0.6))
                                Text(item.name).foregroundStyle(active ? mint : pale)
                                Spacer(minLength: 3)
                                Text(item.group).font(.caption).foregroundStyle(label)
                            }.lineLimit(1).padding(.horizontal, 8).frame(height: 27)
                                .background(active ? mint.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 7))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).help(item.name + " · " + item.group)
                            .accessibilityAddTraits(active ? [.isSelected] : [])
                    }
                }
            }.id(draft.group + "/" + draft.query).frame(height: 138)
                .background(ink.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))
                .overlay {
                    if entries.isEmpty {
                        Button("Сбросить фильтры") { draft.group = ""; draft.query = "" }
                    }
                }
            HStack(spacing: 8) {
                Text("Патроны").fontWeight(.medium)
                Text("1…9999").font(.caption).foregroundStyle(ammo == nil ? orange : label)
                Spacer()
                TextField("250", text: $draft.rounds).frame(width: 71)
                    .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                    .monospacedDigit().accessibilityLabel("Патронов на предмет")
                Stepper("Патроны", value: Binding(get: { ammo ?? 1 }, set: { draft.rounds = String($0) }),
                        in: 1...9999).labelsHidden()
            }
            HStack(spacing: 8) {
                Button("Выдать") {
                    if let w = chosen, let n = ammo { model.send(.give, [w.id, n]) }
                }.buttonStyle(TileButton(primary: true)).disabled(chosen == nil || ammo == nil)
                Button("В руки") {
                    if let w = chosen { model.send(.equip, [w.id]) }
                }.buttonStyle(TileButton()).disabled(chosen == nil).help("Экипировать уже выданный предмет")
                Button("Выдать всё…") {
                    if let n = ammo {
                        proposal = Proposal(title: "Выдать весь каталог?", hint: "В очередь попадут все \(model.items.count) предметов, независимо от фильтра. Игра может пропустить уже полученные и недоступные предметы.",
                                            action: .all, args: [n], session: model.session)
                    }
                }.buttonStyle(TileButton()).disabled(ammo == nil)
            }.disabled(!model.canSend)
        }
        Slab {
            SwitchRow(title: "Бесконечные патроны", icon: "infinity", on: model.live.flags & 1 != 0) {
                model.send(.unlimited, [$0 ? 1 : 0])
            }
            SwitchRow(title: "Без перезарядки", icon: "arrow.triangle.2.circlepath", on: model.live.flags & 2 != 0) {
                model.send(.clip, [$0 ? 1 : 0])
            }
            Button("Пополнить патроны оружия в руках") { model.send(.refill) }.buttonStyle(TileButton())
        }.disabled(!model.canSend)
    }
    private var carFilters: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(label)
                TextField("Название или код", text: $draft.carQuery)
                    .textFieldStyle(.plain).accessibilityLabel("Поиск транспорта")
                if !draft.carQuery.isEmpty {
                    Button { draft.carQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Очистить поиск транспорта")
                }
            }.padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 32)
                .background(ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
            Picker("Категория транспорта", selection: $draft.carGroup) {
                Text("Все категории").tag(-1)
                ForEach(Vehicle.groups.indices, id: \.self) { i in Text(Vehicle.groups[i]).tag(i) }
            }.labelsHidden().pickerStyle(.menu).frame(width: 152)
        }
    }
    private func carList(_ results: [Vehicle], selected: Vehicle?) -> some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                ForEach(results) { car in
                    let on = selected?.id == car.id
                    Button { draft.car = car.id } label: {
                        HStack(spacing: 7) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? mint : label.opacity(0.6))
                            Text(car.name).foregroundStyle(on ? mint : pale).layoutPriority(1)
                            Spacer(minLength: 3)
                            Text(car.model).font(.system(size: 11, design: .monospaced)).foregroundStyle(label)
                        }.lineLimit(1).padding(.horizontal, 8).frame(height: 27)
                            .background(on ? mint.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help("\(car.name) · \(car.group) · \(car.model)")
                        .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
        }.id("\(draft.carGroup)/\(draft.carQuery)").frame(height: 139)
            .background(ink.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if results.isEmpty {
                    Button("Сбросить фильтры") { draft.carGroup = -1; draft.carQuery = "" }
                }
            }
    }
    private func proposeCar(_ car: Vehicle) {
        let seat = draft.sit && car.canSeat
        let keys = draft.noKey && car.canUseKey
        var text = "\(car.group) · \(car.model)\nМашина появится впереди. Убедись, что там достаточно места."
        if seat { text += "\nПерсонаж сядет за руль." }
        if keys { text += "\nPlus также запросит запуск без ключа." }
        proposal = Proposal(title: "Создать \(car.name)?", hint: text, action: .spawn,
                            args: [car.id, seat ? 1 : 0, keys ? 1 : 0], session: model.session)
    }
    @ViewBuilder private var transport: some View {
        let results = Vehicle.search(model.vehicles, category: draft.carGroup, text: draft.carQuery)
        let car = results.first { $0.id == draft.car } ?? results.first
        Slab {
            HStack {
                Subhead("Создать транспорт")
                Spacer()
                Text("\(results.count) из \(model.vehicles.count)").monospacedDigit().foregroundStyle(label)
            }
            carFilters
            carList(results, selected: car)
            HStack(spacing: 16) {
                Toggle("Сесть за руль", isOn: Binding(get: { draft.sit && car?.canSeat == true },
                                                       set: { draft.sit = $0 }))
                    .disabled(car?.canSeat != true)
                Spacer(minLength: 1)
                Toggle("Без ключа", isOn: Binding(get: { draft.noKey && car?.canUseKey == true },
                                                   set: { draft.noKey = $0 }))
                    .disabled(car?.canUseKey != true)
            }.toggleStyle(.switch).controlSize(.small)
            if let hint = car?.hint { SmallNote(hint) }
            Button {
                if let car { proposeCar(car) }
            } label: {
                Text(car.map { "Создать: \($0.name)…" } ?? "Нет совпадений")
            }.buttonStyle(TileButton(primary: true, height: 38)).disabled(!model.canSend || car == nil)
        }
        Slab {
            HStack {
                Label("Доступ без ключа", systemImage: "key.fill")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                if playing {
                    Text(model.live.inVehicle ? "В машине" : "Пешком").font(.caption).foregroundStyle(mint)
                }
            }
            SmallNote("Открывает двери и снимает блокировку запуска. В салоне действует на текущую машину, пешком на ближайшую без водителя в 5 м. Не выдаёт сюжетный Key Cloner.")
            Button(model.live.inVehicle ? "Разблокировать текущую машину" : "Открыть ближайшую машину") {
                model.send(.access, [model.live.inVehicle ? 0 : 1])
            }.buttonStyle(TileButton()).disabled(!model.canSend)
        }
    }
    @ViewBuilder private var mods: some View {
        Slab {
            Subhead("Персонаж")
            SwitchRow(title: "Бессмертие", icon: "shield.fill", on: model.live.god) {
                model.send(.god, [$0 ? 1 : 0])
            }
            SwitchRow(title: "Бесконечная выносливость", icon: "figure.run", on: model.live.flags & 4 != 0) {
                model.send(.stamina, [$0 ? 1 : 0])
            }
            HStack(spacing: 9) {
                Button("Вылечить") { model.send(.heal) }
                Button("Пополнить броню") { model.send(.armour) }
            }.buttonStyle(TileButton())
            HStack(spacing: 9) {
                Button("Снять розыск") { model.send(.clear) }
                Button("Убрать грязь и кровь") { model.send(.clean) }
            }.buttonStyle(TileButton())
        }.disabled(!model.canSend)
        Slab {
            Subhead("Персонажи и одежда")
            HStack(spacing: 9) {
                Button("Ближайший NPC") { model.send(.npc) }
                Button("Вернуть героя") { model.send(.restore) }
            }.buttonStyle(TileButton()).disabled(!model.canSend)
            HStack(spacing: 9) {
                Button("Скопировать одежду") { model.send(.copyClothes) }
                Button("Сбросить одежду") { model.send(.baseClothes) }
            }.buttonStyle(TileButton()).disabled(!model.canSend)
            SmallNote("Одежда берётся у ближайшего NPC. Верни основного героя перед сохранением сюжета.")
        }
        SmallNote("F4 открывает меню в самой игре. На клавиатуре Mac попробуй Fn + F4. Для доступа к панели отпусти курсор через ⌥ Esc.")
            .padding(.horizontal, 4)
    }
}
