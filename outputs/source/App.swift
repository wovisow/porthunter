import Combine
import SwiftUI

struct Listener: Identifiable, Hashable {
  let start: UInt64
  let port: String, pid: String, name: String, host: String
  var id: String { "\(pid):\(host):\(port)" }
  var local: Bool { host.hasPrefix("127.") || host == "[::1]" }
}
final class Model: ObservableObject {
  @Published var rows = [Listener]()
  @Published var query = ""
  @Published var filter = 0
  @Published var target: Listener?
  @Published var busy = false
  @Published var failed = false
  @Published var stopping = false
  @Published var invalidSelection = false
  @Published var sent: Listener?
  @Published var sentPendingRefresh = false
  @Published var selection: Listener?

  var outcome: String {
    guard let sent else { return "" }
    if failed { return "Результат неизвестен. Обновите список." }
    if sentPendingRefresh { return "Проверяем порт…" }
    let owners = rows.filter { $0.port == sent.port }
    if owners.isEmpty { return "Порт свободен в текущем списке." }
    if owners.contains(where: { $0.pid == sent.pid && $0.start == sent.start }) {
      return "Процесс всё ещё слушает порт."
    }
    if owners.contains(where: { $0.start == 0 }) { return "Результат неизвестен. Обновите список." }
    return "Порт слушает другой процесс."
  }

  func move(_ step: Int) {
    let list = visible
    guard !list.isEmpty, !stopping else { return }
    let index = selection.flatMap { list.firstIndex(of: $0) }
    let next = min(list.count - 1, max(0, index.map { $0 + step } ?? 0))
    open(list[next])
  }

  func open(_ row: Listener) {
    guard !stopping, rows.contains(row) else { return }
    selection = row
    invalidSelection = !uniqueOwner(row)
    target = row
  }

  func uniqueOwner(_ r: Listener) -> Bool {
    rows.filter { $0.port == r.port && $0.host == r.host } == [r]
  }
  @Published var live = true
  @Published var revision = 0
  func clearSelection() {
    guard !stopping else { return }
    selection = nil
    target = nil
  }
  let timer = Timer.publish(every: 4, on: .main, in: .common).autoconnect()
  var visible: [Listener] {
    let matches = rows.filter { r in
      (filter == 0 || (filter == 1) == r.local)
        && (query.isEmpty || (r.name + " " + r.id).localizedCaseInsensitiveContains(query))
    }
    if UInt16(query) != nil {
      return matches.filter { $0.port == query } + matches.filter { $0.port != query }
    }
    return matches
  }
  func refresh() {
    guard !busy && !stopping else { return }
    busy = true
    DispatchQueue.global().async { [self] in
      guard let ptr = ports() else {
        DispatchQueue.main.async { [self] in
          busy = false
          failed = true
        }
        return
      }
      defer { release_ports(ptr) }
      let list = String(cString: ptr).split(separator: "\n").compactMap { line -> Listener? in
        let a = line.components(separatedBy: "\t")
        return a.count == 5 ? Listener(start: UInt64(a[4]) ?? 0, port: a[0], pid: a[1], name: a[2], host: a[3]) : nil
      }
      DispatchQueue.main.async { [self] in
        rows = list
        if let target, !uniqueOwner(target) { invalidSelection = true }
        sentPendingRefresh = false
        if let selection, !visible.contains(selection) { self.selection = nil }
        revision += 1
        busy = false
        failed = false
      }
    }
  }
}
struct Theme {
  let name: String, background: Color, accent: Color, dark: Bool
  init(_ name: String, _ bg: Int, _ tint: Int, _ dark: Bool = true) {
    func color(_ n: Int) -> Color {
      Color(
        red: Double(n >> 16) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
    self.name = name
    background = color(bg)
    accent = color(tint)
    self.dark = dark
  }
  private func shade(_ light: Int, _ night: Int) -> Color {
    let n = dark ? night : light
    return Color(red: Double(n >> 16)/255, green: Double(n >> 8 & 255)/255, blue: Double(n & 255)/255)
  }
  var surface: Color { shade(0xFFFFFF, 0x1C1A28) }
  var ink: Color { shade(0x19172B, 0xF6F5FF) }
  var muted: Color { shade(0x646176, 0xB6B1CA) }
  var danger: Color { shade(0xBA2345, 0xFF879B) }
  var selected: Color {
    name == "Лёд" || name == "Ирис" ? shade(0xEEE9FF, 0x302750) : accent.opacity(0.13)
  }
  static let all = [
    Theme("Мята", 0x101317, 0x60e5c1), Theme("Океан", 0x0c1932, 0x69caff),
    Theme("Ирис", 0x11101A, 0xB29AFF), Theme("Вишня", 0x28141f, 0xff88ac),
    Theme("Янтарь", 0x241e17, 0xffc461), Theme("Лес", 0x10231c, 0x9dec8f),
    Theme("Графит", 0x18191c, 0xd9dce8), Theme("Коралл", 0x291b19, 0xff9775),
    Theme("Лёд", 0xF7F7FC, 0x6242DE, false), Theme("Шалфей", 0xeaf6ee, 0x006643, false),
    Theme("Сирень", 0xf5efff, 0x6c36a6, false), Theme("Песок", 0xfff6e7, 0x944400, false),
    Theme("Неон", 0x120e29, 0xf855ff),
    Theme("Аврора", 0x062128, 0x38ffbb),
    Theme("Космос", 0x0a1030, 0xb3b1ff),
    Theme("Магма", 0x260f0a, 0xff6945),
    Theme("Лайм", 0x171e09, 0xdaff42),
    Theme("Кофе", 0x241816, 0xeac19d),
    Theme("Слива", 0x301335, 0xf7abe8),
    Theme("Полночь", 0x05080f, 0x519dff),
    Theme("Матрица", 0x021209, 0x50ff72),
    Theme("Золото", 0x171407, 0xffe367),
    Theme("Фарфор", 0xf7faff, 0x334678, false),
    Theme("Персик", 0xffeadd, 0x9b3412, false),
    Theme("Пион", 0xffe6f0, 0xa00e54, false),
    Theme("Море", 0xd8f6fa, 0x005d70, false),
    Theme("Лимон", 0xfffbca, 0x796100, false),
    Theme("Бумага", 0xf9f8f3, 0x454545, false),
    Theme("Облако", 0xe8edf6, 0x3e5296, false),
    Theme("Фисташка", 0xe9f8d0, 0x436510, false),
    Theme("Лаванда", 0xeae5ff, 0x4937b1, false),
    Theme("Роза", 0xffeaea, 0xa52135, false),
    Theme("Бирюза", 0xd6fff3, 0x006453, false),
    Theme("Дюна", 0xeee3d3, 0x6a4125, false),
    Theme("Снег", 0xffffff, 0x0066cc, false),
    Theme("Абрикос", 0xffeacc, 0x934b00, false),
  ]
}
func copyText(_ s: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(s, forType: .string)
}
let names = ["Русский", "English", "Español", "Français", "Deutsch"]
let codes = ["RU", "EN", "ES", "FR", "DE"]
let themeNames = [
  [
    "Мята", "Океан", "Ирис", "Вишня", "Янтарь", "Лес", "Графит", "Коралл", "Лёд", "Шалфей",
    "Сирень", "Песок", "Неон", "Аврора", "Космос", "Магма", "Лайм", "Кофе", "Слива", "Полночь",
    "Матрица", "Золото", "Фарфор", "Персик", "Пион", "Море", "Лимон", "Бумага", "Облако",
    "Фисташка", "Лаванда", "Роза", "Бирюза", "Дюна", "Снег", "Абрикос",
  ],
  [
    "Mint", "Ocean", "Iris", "Cherry", "Amber", "Forest", "Graphite", "Coral", "Ice", "Sage",
    "Lilac", "Sand", "Neon", "Aurora", "Cosmos", "Magma", "Lime", "Coffee", "Plum", "Midnight",
    "Matrix", "Gold", "Porcelain", "Peach", "Peony", "Sea", "Lemon", "Paper", "Cloud", "Pistachio",
    "Lavender", "Rose", "Turquoise", "Dune", "Snow", "Apricot",
  ],
  [
    "Menta", "Océano", "Iris", "Cereza", "Ámbar", "Bosque", "Grafito", "Coral", "Hielo", "Salvia",
    "Lila", "Arena", "Neón", "Aurora", "Cosmos", "Magma", "Lima", "Café", "Ciruela", "Medianoche",
    "Matriz", "Oro", "Porcelana", "Melocotón", "Peonía", "Mar", "Limón", "Papel", "Nube",
    "Pistacho", "Lavanda", "Rosa", "Turquesa", "Duna", "Nieve", "Albaricoque",
  ],
  [
    "Menthe", "Océan", "Iris", "Cerise", "Ambre", "Forêt", "Graphite", "Corail", "Glace", "Sauge",
    "Lilas", "Sable", "Néon", "Aurore", "Cosmos", "Magma", "Citron-vert", "Café", "Prune", "Minuit",
    "Matrice", "Or", "Porcelaine", "Pêche", "Pivoine", "Mer", "Citron", "Papier", "Nuage",
    "Pistache", "Lavande", "Rose", "Turquoise", "Dune", "Neige", "Abricot",
  ],
  [
    "Minze", "Ozean", "Iris", "Kirsche", "Bernstein", "Wald", "Graphit", "Koralle", "Eis", "Salbei",
    "Flieder", "Sand", "Neon", "Polarlicht", "Kosmos", "Magma", "Limette", "Kaffee", "Pflaume",
    "Mitternacht", "Matrix", "Gold", "Porzellan", "Pfirsich", "Pfingstrose", "Meer", "Zitrone",
    "Papier", "Wolke", "Pistazie", "Lavendel", "Rose", "Türkis", "Düne", "Schnee", "Aprikose",
  ],
]
let translations: [String: [String]] = [
  "TCP-порты": ["TCP-порты", "TCP ports", "Puertos TCP", "Ports TCP", "TCP-Ports"],
  "Подробнее": ["Подробнее", "More details", "Más detalles", "Plus de détails", "Mehr Details"],
  "Сбросить поиск": ["Сбросить поиск", "Clear search", "Borrar búsqueda", "Effacer la recherche", "Suche löschen"],
  "Выберите процесс": ["Выберите процесс", "Select a process", "Selecciona un proceso", "Sélectionnez un processus", "Prozess auswählen"],
  "Проверьте запрос или фильтр.": ["Проверьте запрос или фильтр.", "Check the search or filter.", "Revisa la búsqueda o el filtro.", "Vérifiez la recherche ou le filtre.", "Suche oder Filter prüfen."],
  "Нет активных TCP-портов.": ["Нет активных TCP-портов.", "No listening TCP ports.", "No hay puertos TCP activos.", "Aucun port TCP actif.", "Keine aktiven TCP-Ports."],
  "Язык": ["Язык", "Language", "Idioma", "Langue", "Sprache"],
  "Тема": ["Тема", "Theme", "Tema", "Thème", "Design"],
  "Тёмные": ["Тёмные", "Dark", "Oscuros", "Sombres", "Dunkel"],
  "Светлые": ["Светлые", "Light", "Claros", "Clairs", "Hell"],
  "Каждые 4 с": ["Каждые 4 с", "Every 4 s", "Cada 4 s", "Toutes les 4 s", "Alle 4 s"],
  "Автообновление списка": [
    "Автообновление списка", "Auto-refresh list", "Actualizar lista automáticamente",
    "Actualisation automatique", "Liste automatisch aktualisieren",
  ],
  "Обновить": ["Обновить", "Refresh", "Actualizar", "Actualiser", "Aktualisieren"],
  "Порт, процесс, PID или адрес": [
    "Порт, процесс, PID или адрес", "Port, process, PID or address",
    "Puerto, proceso, PID o dirección", "Port, processus, PID ou adresse",
    "Port, Prozess, PID oder Adresse",
  ],
  "Все": ["Все", "All", "Todos", "Tous", "Alle"],
  "Локальные": ["Локальные", "Local", "Locales", "Locaux", "Lokal"],
  "Прочие": ["Прочие", "Other", "Otros", "Autres", "Andere"],
  "Порт": ["Порт", "Port", "Puerto", "Port", "Port"],
  "Процесс": ["Процесс", "Process", "Proceso", "Processus", "Prozess"],
  "Адрес": ["Адрес", "Address", "Dirección", "Adresse", "Adresse"],
  "Все интерфейсы": [
    "Все интерфейсы", "All interfaces", "Todas las interfaces", "Toutes les interfaces",
    "Alle Schnittstellen",
  ],
  "На странице": ["На странице", "Per page", "Por página", "Par page", "Pro Seite"],
  "Нет совпадений": [
    "Нет совпадений", "No matches", "Sin resultados", "Aucun résultat", "Keine Treffer",
  ],
  "Получаем данные…": [
    "Получаем данные…", "Loading…", "Cargando…", "Chargement…", "Wird geladen…",
  ],
  "Ошибка чтения портов": [
    "Ошибка чтения портов", "Cannot read ports", "Error al leer los puertos",
    "Lecture des ports impossible", "Ports nicht lesbar",
  ],
  "Закрыть": ["Закрыть", "Close", "Cerrar", "Fermer", "Schließen"],
  "Процессор": ["Процессор", "CPU", "CPU", "Processeur", "CPU"],
  "Память": ["Память", "Memory", "Memoria", "Mémoire", "Speicher"],
  "Время работы": ["Время работы", "Uptime", "Tiempo activo", "Durée", "Laufzeit"],
  "Родительский PID": ["Родительский PID", "Parent PID", "PID padre", "PID parent", "Eltern-PID"],
  "Исполняемый файл": [
    "Исполняемый файл", "Executable", "Ejecutable", "Exécutable", "Programmdatei",
  ],
  "Данные процесса недоступны": [
    "Данные процесса недоступны", "Process details unavailable", "Datos no disponibles",
    "Informations indisponibles", "Prozessdaten nicht verfügbar",
  ],
  "Слушающие адреса TCP": [
    "Слушающие адреса TCP", "TCP listeners", "Direcciones TCP en escucha", "Adresses TCP en écoute",
    "TCP-Listener",
  ],
  "Нет открытых портов": [
    "Нет открытых портов", "No open ports", "Sin puertos abiertos", "Aucun port ouvert",
    "Keine offenen Ports",
  ],
  "Копировать PID": ["Копировать PID", "Copy PID", "Copiar PID", "Copier le PID", "PID kopieren"],
  "Копировать адрес": [
    "Копировать адрес", "Copy address", "Copiar dirección", "Copier l’adresse", "Adresse kopieren",
  ],
  "Показать в Finder": [
    "Показать в Finder", "Show in Finder", "Mostrar en Finder", "Afficher dans le Finder",
    "Im Finder anzeigen",
  ],
  "Обновить данные": [
    "Обновить данные", "Refresh details", "Actualizar datos", "Actualiser les données",
    "Daten aktualisieren",
  ],
  "Завершить процесс…": [
    "Завершить процесс…", "Stop process…", "Finalizar proceso…", "Arrêter le processus…",
    "Prozess beenden…",
  ],
  "Завершить": ["Завершить", "Stop", "Finalizar", "Arrêter", "Beenden"],
  "Отмена": ["Отмена", "Cancel", "Cancelar", "Annuler", "Abbrechen"],
  "Список устарел. Обновите данные.": [
    "Список устарел. Обновите данные.",
    "List outdated. Refresh the data.",
    "Lista desactualizada. Actualiza los datos.",
    "Liste obsolète. Actualisez les données.",
    "Liste veraltet. Daten aktualisieren.",
  ],
  "SIGTERM отправлен": [
    "SIGTERM отправлен",
    "SIGTERM sent",
    "SIGTERM enviado",
    "SIGTERM envoyé",
    "SIGTERM gesendet",
  ],
  "Результат неизвестен. Обновите список.": [
    "Результат неизвестен. Обновите список.",
    "Result unknown. Refresh the list.",
    "Resultado desconocido. Actualiza la lista.",
    "Résultat inconnu. Actualisez la liste.",
    "Ergebnis unbekannt. Liste aktualisieren.",
  ],
  "Проверяем порт…": [
    "Проверяем порт…",
    "Checking port…",
    "Comprobando puerto…",
    "Vérification du port…",
    "Port wird geprüft…",
  ],
  "Порт свободен в текущем списке.": [
    "Порт свободен в текущем списке.",
    "Port free in this snapshot.",
    "Puerto libre en la lista actual.",
    "Port libre dans cette liste.",
    "Port in dieser Liste frei.",
  ],
  "Процесс всё ещё слушает порт.": [
    "Процесс всё ещё слушает порт.",
    "Process is still listening.",
    "El proceso sigue escuchando.",
    "Le processus écoute toujours.",
    "Prozess lauscht weiterhin.",
  ],
  "Порт слушает другой процесс.": [
    "Порт слушает другой процесс.",
    "Another process is listening.",
    "Otro proceso está escuchando.",
    "Un autre processus écoute.",
    "Ein anderer Prozess lauscht.",
  ],
  "Цель изменилась или неоднозначна. Выберите процесс заново.": [
    "Цель изменилась или неоднозначна. Выберите процесс заново.",
    "Target changed or ambiguous. Select the process again.",
    "Destino ambiguo o cambiado. Vuelve a elegir el proceso.",
    "Cible modifiée ou ambiguë. Resélectionnez le processus.",
    "Ziel geändert oder mehrdeutig. Prozess erneut auswählen.",
  ],
  "Не удалось проверить процесс. Сигнал не отправлен. Обновите данные.": [
    "Не удалось проверить процесс. Сигнал не отправлен. Обновите данные.",
    "Cannot verify process. No signal sent. Refresh the data.",
    "No se pudo verificar el proceso. No se envió la señal. Actualiza los datos.",
    "Processus non vérifié. Aucun signal envoyé. Actualisez les données.",
    "Prüfung fehlgeschlagen. Kein Signal gesendet. Daten aktualisieren.",
  ],
  "Не удалось отправить SIGTERM. Проверьте права и обновите данные.": [
    "Не удалось отправить SIGTERM. Проверьте права и обновите данные.",
    "SIGTERM failed. Check permissions and refresh.",
    "Falló SIGTERM. Comprueba los permisos y actualiza.",
    "Échec de SIGTERM. Vérifiez les autorisations et actualisez.",
    "SIGTERM fehlgeschlagen. Rechte prüfen und aktualisieren.",
  ],
  "Проверка процесса…": [
    "Проверка процесса…",
    "Verifying process…",
    "Verificando proceso…",
    "Vérification du processus…",
    "Prozess wird geprüft…",
  ],
  "SIGTERM затронет все соединения процесса. Возможна потеря несохранённых данных.": [
    "SIGTERM затронет все соединения процесса. Возможна потеря несохранённых данных.",
    "SIGTERM affects all process connections. Unsaved data may be lost.",
    "SIGTERM afecta a todas las conexiones del proceso. Podrías perder datos sin guardar.",
    "SIGTERM affecte toutes les connexions du processus. Les données non enregistrées risquent d’être perdues.",
    "SIGTERM betrifft alle Verbindungen des Prozesses. Ungespeicherte Daten können verloren gehen.",
  ],
]
func translate(_ key: String, _ lang: Int) -> String { translations[key]?[lang] ?? key }
struct Dashboard: View {
  @StateObject var m = Model()
  @AppStorage("palette") var palette = 8
  @AppStorage("language") var language = 0
  @StateObject var ui = Interaction()
  @FocusState private var searching: Bool
  @FocusState private var listFocused: Bool
  var theme: Theme { Theme.all.indices.contains(palette) ? Theme.all[palette] : Theme.all[0] }
  func t(_ key: String) -> String { translate(key, language) }
  var search: some View {
    HStack(spacing: 8) {
      Button { searching = true } label: {
        Image(systemName: "magnifyingglass")
      }.buttonStyle(.plain).keyboardShortcut("f").help("⌘F")
      TextField(t("Порт, процесс, PID или адрес"), text: $m.query)
        .textFieldStyle(.plain).focused($searching).foregroundStyle(theme.ink)
        .onSubmit { if let row = m.visible.first { listFocused = true; m.open(row) } }
        .onKeyPress(.downArrow) { listFocused = true; m.move(1); return .handled }
      if m.query.isEmpty {
        Text("⌘F").font(.caption).padding(4).background(theme.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 5))
      } else {
        Button { m.query = "" } label: { Image(systemName: "xmark.circle.fill") }
          .buttonStyle(.plain).help(t("Сбросить поиск"))
      }
    }.padding(.horizontal, 11).frame(height: 36).foregroundStyle(theme.muted)
      .background(theme.surface, in: RoundedRectangle(cornerRadius: 11))
      .overlay(RoundedRectangle(cornerRadius: 11).stroke(searching ? theme.accent : theme.ink.opacity(0.11)))
      .onChange(of: m.query) { m.clearSelection() }
  }
  var header: some View {
    HStack(spacing: 14) {
      HStack(spacing: 6) {
        Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 36, height: 36)
          .accessibilityHidden(true)
        Text("Port Hunter").font(.system(size: 17, weight: .semibold)).tracking(-0.45)
      }.fixedSize()
      Spacer(minLength: 0)
      search.frame(maxWidth: 410)
      Spacer(minLength: 0)
      Button(action: m.refresh) {
        if m.busy { ProgressView().controlSize(.small) }
        else { Image(systemName: "arrow.clockwise").font(.system(size: 15, weight: .medium)) }
      }.frame(width: 24).buttonStyle(.plain).keyboardShortcut("r").disabled(m.busy || m.stopping)
        .help(t("Обновить")).accessibilityLabel(t("Обновить"))
      Button {
        ui.palette = true
      } label: {
        Image(systemName: "paintpalette").font(.title2)
      }.buttonStyle(.plain).help(t("Тема"))
        .popover(isPresented: $ui.palette) {
          VStack(alignment: .leading, spacing: 12) {
            ForEach([true, false], id: \.self) { dark in
              Text(t(dark ? "Тёмные" : "Светлые")).font(.headline)
              LazyVGrid(columns: Array(repeating: GridItem(.fixed(36)), count: 6), spacing: 8) {
                ForEach(Theme.all.indices.filter { Theme.all[$0].dark == dark }, id: \.self) { i in
                  let p = Theme.all[i]
                  Button {
                    palette = i
                  } label: {
                    Circle().fill(p.background).frame(width: 34, height: 34).overlay(
                      Circle().stroke(.primary.opacity(0.16))
                    ).overlay {
                      Image(systemName: i == palette ? "checkmark" : "circle.fill").font(
                        .system(size: i == palette ? 15 : 11, weight: .bold)
                      ).foregroundStyle(p.accent)
                    }
                  }.buttonStyle(.plain).help(themeNames[language][i]).accessibilityLabel(
                    themeNames[language][i])
                }
              }
            }
            Text(themeNames[language][palette]).foregroundStyle(theme.muted)
          }.padding(20).frame(width: 310)
        }
      Menu {
        ForEach(names.indices, id: \.self) { i in
          Button {
            language = i
          } label: {
            Label(names[i], systemImage: language == i ? "checkmark" : "globe")
          }
        }
      } label: {
        Label(codes[language], systemImage: "globe")
      }.menuStyle(.borderlessButton).fixedSize().help(t("Язык"))
    }
  }
  var tabs: some View {
    HStack(spacing: 22) {
      ForEach(0..<3, id: \.self) { i in
        Button {
          m.filter = i
          m.clearSelection()
        } label: {
          Text(t(["Все", "Локальные", "Прочие"][i]))
            .font(.system(size: 13, weight: .semibold)).frame(height: 36)
            .foregroundStyle(m.filter == i ? theme.accent : theme.muted)
            .overlay(alignment: .bottom) {
              if m.filter == i { Capsule().fill(theme.accent).frame(height: 2) }
            }
        }.buttonStyle(.plain).accessibilityAddTraits(m.filter == i ? .isSelected : [])
      }
      Spacer()
    }.overlay(alignment: .bottom) { Divider().opacity(0.45) }
  }
  func row(_ r: Listener, addressWidth: CGFloat) -> some View {
    let chosen = m.selection == r
    return Button { listFocused = true; m.open(r) } label: {
      HStack(spacing: 10) {
        Text(r.port).font(.system(size: 14, weight: .semibold, design: .monospaced))
          .foregroundStyle(chosen ? theme.accent : theme.ink).frame(width: 62, alignment: .leading)
        Text(r.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
          .truncationMode(.middle).help(r.name).frame(maxWidth: .infinity, alignment: .leading)
        Text(r.pid).frame(width: 65, alignment: .trailing).foregroundStyle(theme.muted)
        Text(r.host == "*" ? t("Все интерфейсы") : r.host)
          .lineLimit(1).truncationMode(.middle).help(r.host)
          .frame(width: addressWidth, alignment: .trailing)
      }.font(.system(size: 13, design: .monospaced))
        .padding(.horizontal, 12).frame(height: 42).contentShape(Rectangle())
        .background(chosen ? theme.selected : ui.hover == r.id ? theme.ink.opacity(0.045) : .clear,
                    in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(chosen && listFocused ? theme.accent : .clear))
    }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
      .onHover { inside in
        if inside { ui.hover = r.id } else if ui.hover == r.id { ui.hover = "" }
      }.contextMenu {
        Button(t("Копировать адрес")) { copyText(r.host + ":" + r.port) }
        Button(t("Копировать PID")) { copyText(r.pid) }
      }
  }
  var empty: some View {
    VStack(spacing: 10) {
      if m.busy {
        ProgressView()
        Text(t("Получаем данные…"))
      } else {
        Image(systemName: m.failed ? "exclamationmark.triangle" : "rectangle.and.text.magnifyingglass")
          .font(.system(size: 28)).foregroundStyle(m.failed ? theme.danger : theme.accent)
        Text(t(m.failed ? "Ошибка чтения портов" : m.rows.isEmpty ? "Нет активных TCP-портов." : "Нет совпадений"))
          .font(.headline)
        if !m.failed && !m.rows.isEmpty {
          Text(t("Проверьте запрос или фильтр.")).foregroundStyle(theme.muted)
          Button(t("Сбросить поиск")) { m.query = ""; m.filter = 0 }
        } else { Button(t("Обновить"), action: m.refresh) }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
  var table: some View {
    GeometryReader { geo in
      let addressWidth = min(245, max(142, geo.size.width * 0.31))
      let matches = m.visible
      VStack(spacing: 0) {
        tabs
        HStack(spacing: 10) {
          Text(t("Порт")).frame(width: 62, alignment: .leading)
          Text(t("Процесс")).frame(maxWidth: .infinity, alignment: .leading)
          Text("PID").frame(width: 65, alignment: .trailing)
          Text(t("Адрес")).frame(width: addressWidth, alignment: .trailing)
        }.font(.system(size: 12, weight: .medium)).foregroundStyle(theme.muted)
          .padding(.horizontal, 12).frame(height: 34)
        if matches.isEmpty { empty }
        else {
          ScrollViewReader { proxy in
            ScrollView {
              LazyVStack(spacing: 0) {
                ForEach(matches) { r in
                  row(r, addressWidth: addressWidth)
                    .overlay(alignment: .bottom) { Divider().opacity(m.selection == r ? 0 : 0.34).padding(.horizontal, 12) }
                }
              }
            }.focusable().focused($listFocused).focusEffectDisabled()
              .overlay(RoundedRectangle(cornerRadius: 10).stroke(listFocused && m.selection == nil ? theme.accent : .clear).allowsHitTesting(false))
              .onKeyPress(.downArrow) { m.move(1); return .handled }
              .onKeyPress(.upArrow) { m.move(-1); return .handled }
              .onKeyPress(.return) { if let row = m.selection ?? matches.first { m.open(row) }; return .handled }
              .onAppear { if let row = m.selection { proxy.scrollTo(row.id, anchor: .center) } }
              .onChange(of: geo.size.height) { if let row = m.selection { proxy.scrollTo(row.id) } }
              .onChange(of: m.selection) { if let row = m.selection { proxy.scrollTo(row.id) } }
              .onChange(of: m.query) { if let row = matches.first { proxy.scrollTo(row.id, anchor: .top) } }
              .onChange(of: m.filter) { if let row = matches.first { proxy.scrollTo(row.id, anchor: .top) } }
          }
        }
      }
    }
  }
  var notices: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let sent = m.sent {
        HStack {
          Label(t("SIGTERM отправлен") + " · " + sent.port, systemImage: "paperplane")
          Text(t(m.outcome)).foregroundStyle(theme.muted)
          Spacer()
          Button { m.sent = nil } label: { Image(systemName: "xmark") }.help(t("Закрыть"))
        }.buttonStyle(.plain).foregroundStyle(theme.accent)
      }
      if m.failed {
        HStack {
          Label(t("Список устарел. Обновите данные."), systemImage: "exclamationmark.triangle")
          Spacer()
          Button(t("Обновить"), action: m.refresh).disabled(m.busy)
        }.foregroundStyle(theme.danger)
      }
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      header.padding(.horizontal, 22).padding(.vertical, 12)
      Divider().opacity(0.5)
      VStack(spacing: 8) {
        HStack(spacing: 10) {
          Text(t("TCP-порты")).font(.system(size: 26, weight: .semibold)).tracking(-0.7)
          Text(String(m.visible.count)).font(.system(size: 14, weight: .semibold))
            .foregroundStyle(theme.accent).padding(.horizontal, 9).padding(.vertical, 4)
            .background(theme.selected, in: Capsule())
          Spacer()
          Toggle(t("Каждые 4 с"), isOn: $m.live).toggleStyle(.switch).controlSize(.small)
            .foregroundStyle(theme.muted).help(t("Автообновление списка"))
        }
        if m.sent != nil || m.failed { notices }
        GeometryReader { geo in
          let compact = geo.size.width < 806
          let layout = compact ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
          layout {
            table
            if let row = m.target {
              Card(m: m, r: row, theme: theme, compact: compact, language: language)
                .id(row).frame(width: compact ? nil : min(440, max(310, geo.size.width * 0.356)),
                               height: compact ? min(192, max(166, geo.size.height * 0.47)) : nil)
            }
          }
        }
      }.padding(.horizontal, 24).padding(.top, 17).padding(.bottom, 16)
    }.frame(minWidth: 680, minHeight: 500)
      .background(theme.background).foregroundStyle(theme.ink).tint(theme.accent)
      .preferredColorScheme(theme.dark ? .dark : .light)
      .onAppear { m.refresh() }.onReceive(m.timer) { _ in if m.live { m.refresh() } }
  }
}
final class Interaction: ObservableObject {
  @Published var hover = ""
  @Published var palette = false
}
final class Stats: ObservableObject {
  @Published var fields = [String]()
  @Published var detailsExpanded = false
  @Published var loading = false
  static func verified(_ r: Listener, identity: (Int32) -> UInt64, read: () -> [String]) -> [String] {
    guard let pid = Int32(r.pid), r.start != 0, identity(pid) == r.start else { return [] }
    let fields = read()
    return identity(pid) == r.start ? fields : []
  }
  func load(_ r: Listener) {
    guard !loading else { return }
    loading = true
    DispatchQueue.global().async {
      let result = Stats.verified(r, identity: hunter_start) {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-p", r.pid, "-o", "ppid=,pcpu=,rss=,etime=,comm="]
        task.standardOutput = pipe
        var values = [String]()
        do {
          try task.run()
          let data = pipe.fileHandleForReading.readDataToEndOfFile()
          values = String(decoding: data, as: UTF8.self).trimmingCharacters(
            in: .whitespacesAndNewlines
          ).split(maxSplits: 4, whereSeparator: { $0.isWhitespace }).map(String.init)
        } catch {}
        return values
      }
      DispatchQueue.main.async {
        self.fields = result
        self.loading = false
      }
    }
  }
}
struct Card: View {
  @ObservedObject var m: Model
  let r: Listener, theme: Theme
  @StateObject var stats = Stats()
  var compact = false
  var endpoints: [Listener] {
    m.rows.filter { $0.pid == r.pid && $0.start == r.start }
  }
  let language: Int
  func t(_ key: String) -> String { translate(key, language) }
  var warning: String? {
    if m.failed { return "Список устарел. Обновите данные." }
    if m.invalidSelection || !m.uniqueOwner(r) || m.target != r {
      return "Цель изменилась или неоднозначна. Выберите процесс заново."
    }
    if r.start == 0 || r.name.isEmpty || r.host.isEmpty {
      return "Не удалось проверить процесс. Сигнал не отправлен. Обновите данные."
    }
    return nil
  }
  func confirmation() -> NSAlert {
    let alert = NSAlert()
    alert.icon = NSApplication.shared.applicationIconImage
    alert.messageText = t("Завершить") + " \(r.name) (PID \(r.pid))?"
    alert.informativeText =
      t("SIGTERM затронет все соединения процесса. Возможна потеря несохранённых данных.")
    let summary = NSTextField(labelWithString: "TCP   \(r.host):\(r.port)    ·    PID \(r.pid)")
    summary.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
    summary.lineBreakMode = .byTruncatingMiddle
    summary.frame = NSRect(x: 0, y: 0, width: 310, height: 24)
    summary.toolTip = summary.stringValue
    alert.accessoryView = summary
    alert.addButton(withTitle: t("Отмена")).keyEquivalent = "\r"
    let destructive = alert.addButton(withTitle: t("Завершить"))
    destructive.hasDestructiveAction = true
    destructive.keyEquivalent = ""
    alert.window.defaultButtonCell = alert.buttons[0].cell as? NSButtonCell
    alert.window.initialFirstResponder = alert.buttons[0]
    return alert
  }
  func confirm(_ alert: NSAlert) -> Bool {
    // AppKit can reassign NSAlert key equivalents during layout.
    let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      guard NSApp.modalWindow === alert.window, [36, 53, 76].contains(event.keyCode) else {
        return event
      }
      NSApp.stopModal(withCode: .alertFirstButtonReturn)
      return nil
    }
    guard let monitor else { return false }
    defer { NSEvent.removeMonitor(monitor) }
    return alert.runModal() == .alertSecondButtonReturn
  }
  func stop() {
    guard !m.busy, !m.stopping, warning == nil else { return }
    m.stopping = true
    let alert = confirmation()
    guard confirm(alert), warning == nil else {
      m.stopping = false
      return
    }
    let selected = r
    DispatchQueue.global(qos: .userInitiated).async {
      let result = stop_listener(Int32(selected.pid) ?? 0, UInt16(selected.port) ?? 0,
                                 selected.start, selected.name, selected.host)
      DispatchQueue.main.async {
        if result == 0 {
          m.sent = selected
          m.sentPendingRefresh = true
          m.target = nil
          m.selection = nil
        } else {
          let error = NSAlert()
          switch result {
          case 1:
            m.invalidSelection = true
            error.messageText = t("Цель изменилась или неоднозначна. Выберите процесс заново.")
          case 3:
            error.messageText = t("Не удалось отправить SIGTERM. Проверьте права и обновите данные.")
          default:
            m.failed = true
            error.messageText = t("Не удалось проверить процесс. Сигнал не отправлен. Обновите данные.")
          }
          error.runModal()
        }
        m.stopping = false
        m.refresh()
      }
    }
  }
  func copyButton(_ value: String, _ label: String) -> some View {
    Button { copyText(value) } label: {
      Image(systemName: "doc.on.doc").frame(width: 24, height: 24)
    }.buttonStyle(.plain).foregroundStyle(theme.accent).help(t(label))
      .accessibilityLabel(t(label) + " " + value)
  }
  func metric(_ title: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(t(title)).font(.system(size: 12)).foregroundStyle(theme.muted).lineLimit(2)
      Text(value).font(.system(size: 13, weight: .medium, design: .monospaced))
        .lineLimit(1).minimumScaleFactor(0.75).help(value)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  var identity: some View {
    VStack(alignment: .leading, spacing: compact ? 1 : 4) {
      Text(r.name).font(.system(size: 18, weight: .semibold)).lineLimit(1)
        .truncationMode(.middle).help(r.name).textSelection(.enabled)
      Text(":" + r.port).font(.system(size: compact ? 26 : 34, weight: .semibold, design: .rounded))
        .foregroundStyle(theme.accent).textSelection(.enabled)
      HStack(spacing: 6) {
        Text("PID " + r.pid).font(.system(size: 13, design: .monospaced)).foregroundStyle(theme.muted)
        copyButton(r.pid, "Копировать PID")
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  var details: some View {
    let fields = warning == nil ? stats.fields : []
    return VStack(alignment: .leading, spacing: compact ? 4 : 8) {
      VStack(alignment: .leading, spacing: compact ? 0 : 4) {
        Text(t("Слушающие адреса TCP")).font(.system(size: 12)).foregroundStyle(theme.muted)
        if warning == nil {
          ForEach(endpoints) { item in
            let value = item.host + ":" + item.port
            HStack {
              Text(value).font(.system(size: 13, design: .monospaced))
                .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(value)
              Spacer(minLength: 0)
              copyButton(value, "Копировать адрес")
            }
          }
        } else { Text("—") }
      }
      if fields.count == 5 {
        VStack(alignment: .leading, spacing: compact ? 0 : 5) {
          Text(t("Исполняемый файл")).font(.system(size: 12)).foregroundStyle(theme.muted)
          HStack {
            Text(fields[4]).font(.system(size: 12, design: .monospaced)).lineLimit(3)
              .truncationMode(.middle).help(fields[4]).textSelection(.enabled)
            Spacer(minLength: 0)
            if fields[4].hasPrefix("/") {
              Button {
                guard let pid = Int32(r.pid), hunter_start(pid) == r.start else {
                  m.invalidSelection = true
                  return
                }
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: fields[4])])
              } label: { Image(systemName: "folder").frame(width: 24, height: 24) }
              .buttonStyle(.plain).foregroundStyle(theme.accent).help(t("Показать в Finder"))
                .accessibilityLabel(t("Показать в Finder"))
            }
          }
        }
        DisclosureGroup(t("Подробнее"), isExpanded: $stats.detailsExpanded) {
          VStack(spacing: 6) {
            HStack {
              metric("Процессор", fields[1] + " %")
              metric("Память", String(format: "%.1f MiB", (Double(fields[2]) ?? 0) / 1024))
            }
            HStack {
              metric("Время работы", fields[3])
              metric("Родительский PID", fields[0])
            }
          }.padding(.vertical, 4)
        }.foregroundStyle(theme.muted)
      } else if stats.loading {
        ProgressView(t("Получаем данные…")).controlSize(.small)
      } else if warning == nil {
        Text(t("Данные процесса недоступны")).foregroundStyle(theme.muted)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  var action: some View {
    VStack(spacing: 6) {
      if !compact && m.stopping {
        ProgressView(t("Проверка процесса…")).controlSize(.small)
      } else if !compact, let warning {
        Text(t(warning)).font(.system(size: 12)).foregroundStyle(theme.danger)
          .fixedSize(horizontal: false, vertical: true)
      }
      Button(role: .destructive, action: stop) {
        Label(t("Завершить процесс…"), systemImage: "stop.circle")
          .font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 36)
          .background(theme.danger.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
      }.buttonStyle(.plain).foregroundStyle(theme.danger)
        .disabled(m.busy || m.stopping || warning != nil)
    }
  }
  var body: some View {
    VStack(spacing: 10) {
      if compact {
        HStack(alignment: .top, spacing: 18) {
          VStack(alignment: .leading, spacing: 2) {
            identity
            Spacer(minLength: 0)
            action
          }.frame(width: 198)
          ScrollView {
            VStack(alignment: .leading, spacing: 6) {
              if m.stopping {
                ProgressView(t("Проверка процесса…")).controlSize(.small)
              } else if let warning {
                Text(t(warning)).font(.system(size: 12)).foregroundStyle(theme.danger)
                  .fixedSize(horizontal: false, vertical: true)
              }
              details
            }.padding(.trailing, 34)
          }
        }
      } else {
        identity.padding(.trailing, 24)
        Divider()
        ScrollView { details.padding(.trailing, 5) }
      }
      if !compact { action }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .padding(compact ? 12 : 20)
      .overlay(alignment: .topTrailing) {
        Button { m.clearSelection() } label: {
          Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
            .frame(width: 26, height: 26).background(theme.ink.opacity(0.05), in: Circle())
        }.buttonStyle(.plain).keyboardShortcut(.cancelAction).foregroundStyle(theme.muted)
          .disabled(m.stopping).help(t("Закрыть")).accessibilityLabel(t("Закрыть")).padding(compact ? 8 : 15)
      }
      .background(theme.surface, in: RoundedRectangle(cornerRadius: 22))
      .shadow(color: Color.black.opacity(0.045), radius: 9, y: 3)
      .onAppear { stats.load(r) }
      .onChange(of: m.revision) { if warning == nil { stats.load(r) } }
  }
}
#if !HUNTER_TESTS
@main struct Hunter: App {
  var body: some Scene {
    Window("Port Hunter", id: "main") { Dashboard() }.defaultSize(width: 920, height: 580)
      .windowStyle(.hiddenTitleBar)
  }
}
#endif
