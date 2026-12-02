extends RefCounted
## The game's two languages (Settings, "language"). Text is keyed by the words it was written in:
## the interface and the zones in English, the opening, Anxiety, the film camera and the menus in
## Russian. Each locale carries the other side: "ru" turns the English keys into Russian, "en"
## turns the Russian keys into English. A Label translates its text by itself; code that builds
## a line from pieces (or reveals it letter by letter) calls tr() on each piece.

## English -> Russian.
const Pad = preload("res://scenes/ui/pad.gd")

static var installed: Array[Translation] = []
const RU := {
	# Hero and boss bars, results.
	"VITALITY  /  STAMINA": "ЗДОРОВЬЕ  /  ВЫНОСЛИВОСТЬ",
	"THE ASH GATEKEEPER": "ПЕПЕЛЬНЫЙ ПРИВРАТНИК",
	"THE GATE WATCHER": "СТРАЖ ВОРОТ",
	"WATCHER DEFEATED": "СТРАЖ ПОВЕРЖЕН",
	"YOU FELL": "ТЫ ПАЛ",
	"THE RUINS FALL SILENT": "РУИНЫ ЗАТИХЛИ",
	"T / Menu   Begin again": "T / Menu   Начать заново",
	"T / Menu   Retry from the ruins entrance": "T / Menu   Заново у входа в руины",
	"T / Menu   Rise again": "T / Menu   Подняться снова",
	"T / Menu   Rise at the bonfire": "T / Menu   Подняться у костра",
	"T / Menu   Rise at the forest's edge": "T / Menu   Подняться на опушке",
	"OUTER RUINS   /   %d LEFT": "ВНЕШНИЕ РУИНЫ   /   ОСТАЛОСЬ: %d",
	"THE ASH GATEKEEPER  ·  %s": "ПЕПЕЛЬНЫЙ ПРИВРАТНИК  ·  %s",
	# Key bindings.
	"WASD Move · LMB Slash · R Heavy · RMB Block · Q Parry · Space Dodge · MMB Lock":
		"WASD Ход · ЛКМ Удар · R Тяжёлый · ПКМ Блок · Q Парир. · Space Уворот · СКМ Цель",
	"Shift / L3  Sprint   ·   Tab / D-pad  Weapon   ·   F / X  Jump   ·   E / A  Gate   ·   T  Retry   ·   F2  Debug":
		"Shift / L3  Бег   ·   Tab / D-pad  Оружие   ·   F / X  Прыжок   ·   E / A  Ворота   ·   T  Заново   ·   F2  Отладка",
	"Xbox    LS / RS  Move / Look   ·   RB / RT  Attacks   ·   LB  Block   ·   LT  Parry   ·   B  Dodge   ·   R3  Lock    |    T / Menu  Retry   ·   F2  Debug":
		"Xbox    LS / RS  Ход / Взгляд   ·   RB / RT  Удары   ·   LB  Блок   ·   LT  Парир.   ·   B  Уворот   ·   R3  Цель    |    T / Menu  Заново   ·   F2  Отладка",
	"WASD  Move  ·  LMB / R  Attack  ·  RMB / Q  Guard / Parry  ·  Space / F  Dodge / Jump  ·  Shift  Sprint  ·  Tab  Weapon  ·  E  Rest  ·  T  Retry":
		"WASD  Ход  ·  ЛКМ / R  Удар  ·  ПКМ / Q  Блок / Парир.  ·  Space / F  Уворот / Прыжок  ·  Shift  Бег  ·  Tab  Оружие  ·  E  Отдых  ·  T  Заново",
	"WASD  Move  ·  LMB / R  Attack  ·  RMB / Q  Guard / Parry  ·  Space / F  Dodge / Jump  ·  Shift  Sprint  ·  Tab  Weapon  ·  T  Retry":
		"WASD  Ход  ·  ЛКМ / R  Удар  ·  ПКМ / Q  Блок / Парир.  ·  Space / F  Уворот / Прыжок  ·  Shift  Бег  ·  Tab  Оружие  ·  T  Заново",
	# Prompts.
	"OUTER RUINS\nE / A   Open the seal": "ВНЕШНИЕ РУИНЫ\nE / A   Снять печать",
	"E / A   Rest at the bonfire": "E / A   Отдохнуть у костра",
	"E / A   Kindle the bonfire": "E / A   Разжечь костёр",
	"E / A   Sit": "E / A   Сесть",
	"E / A   Step into the eclipse": "E / A   Шагнуть в затмение",
	"E / A   Touch": "E / A   Коснуться",
	"E / A   Turn the marked stone": "E / A   Повернуть меченый камень",
	# Notices.
	"OUTER RUINS": "ВНЕШНИЕ РУИНЫ",
	"BONFIRE LIT": "КОСТЁР РАЗОЖЖЁН",
	"Critical": "Критический удар",
	"Exhausted": "Выдохся",
	"Guard broken": "Защита пробита",
	"Not enough focus": "Не хватает сосредоточения",
	"Out of stamina": "Нет выносливости",
	"Parried  ·  Counter now": "Парировано  ·  Контратакуй",
	"Posture broken  ·  Strike now": "Стойка сломлена  ·  Бей",
	# Zones.
	"THE THORNWOOD": "ТЕРНОВНИК",
	"THE ASCENT": "ПОДЪЁМ",
	"THE ASHEN HAMLET": "ПЕПЕЛЬНЫЙ ПОСАД",
	"THE BARROW DOWNS": "КУРГАНЫ",
	"THE FLOODED CROSSING": "ЗАТОПЛЕННАЯ ПЕРЕПРАВА",
	"THE GROWN-TOGETHER": "СРОСШИЙСЯ",
	"THE LOST ONE": "ПРОПАЩИЙ",
	"THE WASTES": "ПУСТОШЬ",
	# Foes.
	"ASH HOOKER": "ПЕПЕЛЬНЫЙ КРЮЧНИК",
	"ASH HUSK": "ПЕПЕЛЬНАЯ ОБОЛОЧКА",
	"ASH SHIELDBEARER": "ПЕПЕЛЬНЫЙ ЩИТОНОСЕЦ",
	"ASHBOUND BRUTE": "СКОВАННЫЙ ПЕПЛОМ ГРОМИЛА",
	"BONE SENTRY": "КОСТЯНОЙ ЧАСОВОЙ",
	"CINDER CRAWLER": "УГОЛЬНЫЙ ПОЛЗУН",
	"BRAMBLE BRUTE": "ТЕРНОВЫЙ ГРОМИЛА",
	"CINDER THROWER": "МЕТАТЕЛЬ УГЛЕЙ",
	"HOLLOW WOODSMAN": "ПОЛЫЙ ЛЕСОРУБ",
	"PALE SPEARMAN": "БЛЕДНЫЙ КОПЕЙЩИК",
	"THORN CRAWLER": "ТЕРНОВЫЙ ПОЛЗУН",
	"TORCH WATCHMAN": "ДОЗОРНЫЙ С ФАКЕЛОМ",
	# The road.
	"Far to the east, a gate answers": "Далеко на востоке отзываются ворота",
	"WARDEN: There's a bell up past the roots. It won't ring for you. Not while the thing in the hamlet's square still breathes.":
		"СМОТРИТЕЛЬ: Наверху, за корнями, есть колокол. Для тебя он не зазвонит. Пока то, что на площади посада, ещё дышит.",
	"WARDEN: East, past the gate the stone opened. Kill what grew together. Then come back.":
		"СМОТРИТЕЛЬ: На восток, за ворота, что открыл камень. Убей то, что срослось. Потом возвращайся.",
	"WARDEN: So it's done. The bell will answer now. Up past the roots. I'll wait here.":
		"СМОТРИТЕЛЬ: Значит, кончено. Теперь колокол ответит. Наверх, за корни. Я подожду здесь.",
	"WARDEN: You don't have to. Nobody has to.": "СМОТРИТЕЛЬ: Ты не обязан. Никто не обязан.",
	# The titles.
	"Animation": "Анимация",
	"Quaternius  ·  Universal Animation Library (CC0)": "Quaternius  ·  Universal Animation Library (CC0)",
	"Models": "Модели",
	"Kenney  ·  Retro Fantasy, Furniture, Graveyard and Castle kits (CC0)": "Kenney  ·  наборы Retro Fantasy, Furniture, Graveyard и Castle (CC0)",
	"Font": "Шрифт",
	"Tiny5  ·  The Tiny5 Project Authors (SIL Open Font License 1.1)": "Tiny5  ·  авторы проекта Tiny5 (SIL Open Font License 1.1)",
	"Sound and music": "Звук и музыка",
	"Synthesized in code": "Синтезированы в коде игры",
	"Made with": "Сделано на",
	"Thank you.": "Спасибо.",
	# Pause.
	"PAUSED": "ПАУЗА",
	"Rise": "Восстать",
	"Controls": "Управление",
	"Interface:  hidden": "Интерфейс:  скрыт",
	"Interface:  shown": "Интерфейс:  виден",
	"God mode:  on": "Режим бога:  вкл",
	"God mode:  off": "Режим бога:  выкл",
	"Move": "Движение",
	"Camera": "Камера",
	"Light attack": "Лёгкий удар",
	"Heavy attack": "Тяжёлый удар",
	"Block": "Блок",
	"Parry": "Парирование",
	"Roll": "Перекат",
	"Jump": "Прыжок",
	"Sprint": "Бег",
	"Shift (hold)": "Shift (держать)",
	"L3 (press)": "L3 (нажать)",
	"Lock on": "Захват цели",
	"Switch target": "Сменить цель",
	"Wheel ↑ / ↓": "Колесо ↑ / ↓",
	"Right stick < >": "Правый стик < >",
	"Interact": "Взаимодействие",
	"Flask": "Фляга",
	"Rise after death": "Восстать после смерти",
	"Pause": "Пауза",
	"Mouse": "Мышь",
	"LMB": "ЛКМ",
	"RMB": "ПКМ",
	"MMB": "СКМ",
	"Left stick": "Левый стик",
	"Right stick": "Правый стик",
	"D-pad →": "Крестовина →",
	"LB / RB  device": "LB / RB  устройство",
	"PC": "ПК",
	"Space": "Пробел",
	"Resume": "Продолжить",
	"Main menu": "Главное меню",
	"H interface  ·  G god mode  ·  Enter / Esc resume": "H интерфейс  ·  G бессмертие  ·  Enter / Esc продолжить",
	"H interface  ·  Enter / Esc resume": "H интерфейс  ·  Enter / Esc продолжить",
}

## Russian -> English.
const EN := {
	# The opening.
	"Нам всем свойственно думать о своих ошибках.": "We all tend to dwell on our mistakes.",
	"Кто-то даже не может спокойно спать, прокручивая их снова и снова.": "Some can't even sleep, going over them again and again.",
	"И даже если он пытается идти дальше...": "And even if he tries to move on...",
	"...его всё равно затягивает обратно.": "...it still pulls him back.",
	# Anxiety.
	"ТРЕВОГА": "ANXIETY",
	"Проснулся... а какой толк?": "Awake... and what's the point?",
	"Только не говори, что ты хочешь пойти туда... Ты же понимаешь, что это мёртвый номер?":
		"Don't tell me you want to go out there... You do know it's a dead end?",
	"Ничего не выйдет! *Опомнись!*": "It won't work! *Come to your senses!*",
	"А знаешь что, дело твоё...": "You know what, suit yourself...",
	# Apathy.
	"Ты уже и досюда дошёл...": "So you made it this far...",
	"Мне кажется, тебе нужен ~отдых~.": "I think you need some ~rest~.",
	"Сомневаюсь, что в этом есть хоть какой-то смысл...": "I doubt there's any point to it at all...",
	"Хотя решать тебе.": "Then again, it's your call.",
	"Кстати, тебе надо забрать кое-что с кладбища. Дорогу найдёшь по надгробиям. Потом он будет ждать тебя в городе.":
		"By the way, there's something you need to take from the graveyard. The headstones will show you the way. After that, he'll be waiting for you in the town.",
	"E / A   Говорить": "E / A   Talk",
	"E / A   Забрать камень душ": "E / A   Take the soul stone",
	"E / A   Вставить камень душ": "E / A   Set the soul stone",
	"E / A   Сесть": "E / A   Sit",
	# The film camera.
	"< >  Ракурс     H / Select  Скрыть надписи     E / A  Встать": "< >  Angle     H / Select  Hide text     E / A  Stand up",
	"мм": "mm",
	"рыбий глаз": "fisheye",
	"сквозь огонь": "through the fire",
	"через плечо": "over the shoulder",
	"из-за колонны": "behind a pillar",
	"сверху": "from above",
	"профиль": "profile",
	"панорама": "panorama",
	"подглядывание": "peeking",
	# Title and settings.
	"Продолжить": "Continue",
	"Проснуться": "Wake up",
	# Weapons (the choice at the fires).
	"Tab / →   Сменить оружие": "Tab / →   Change weapon",
	"Esc / B   Оставить как есть": "Esc / B   Keep the one in hand",
	"Выбери оружие": "Choose a weapon",
	"Классический меч": "Classic sword",
	"Быстрый меч": "Quick sword",
	"Большой меч": "Greatsword",
	"Молот": "Hammer",
	"Скорость": "Speed",
	"Сила": "Strength",
	"%s (держать)": "%s (hold)",
	"два удара и укол": "two cuts and a thrust",
	"рассекающий удар": "a cleaving blow",
	"выпад вперёд": "a lunge forward",
	"две дуги и широкий взмах": "two arcs and a wide sweep",
	"вихрь вокруг себя": "a whirl all around",
	"рывок с выхватом": "a dash and draw-cut",
	"два тяжёлых взмаха": "two heavy swings",
	"рассечение, не сбить": "a cleave that can't be interrupted",
	"заряженный удар": "a charged blow",
	"второй удар не сбить": "the second blow can't be interrupted",
	"сокрушение с волной": "a crushing blow with a shockwave",
	"удар оземь, волна": "a ground slam with a shockwave",
	"Настройки": "Settings",
	"Выход": "Quit",
	"Назад": "Back",
	"Применить": "Apply",
	"Во вкладке редактора размер задаёт Godot": "In the editor's Game tab Godot sizes the game",
	"Разрешение": "Resolution",
	"Режим окна": "Window mode",
	"Оконный": "Windowed",
	"Полный экран": "Fullscreen",
	"Эксклюзивный": "Exclusive",
	"Вертикальная синхронизация": "V-Sync",
	"Вкл": "On",
	"Выкл": "Off",
	"Масштаб 3D": "3D scale",
	"Пикселизация": "Pixelation",
	"Крупная": "Coarse",
	"Средняя": "Medium",
	"Мелкая": "Fine",
	"Тени": "Shadows",
	"Ограничение FPS": "FPS limit",
	"Без ограничения": "Unlimited",
	"Громкость": "Volume",
	"Язык": "Language",
	"Только в оконном режиме": "Windowed mode only",
}


## Registers both translations with the TranslationServer. A key missing from the current
## locale is looked up in the fallback locale (English), so each side also lists its own keys as
## themselves: Russian text stays Russian under "ru". Button names in the text follow the device
## in use (scenes/ui/pad.gd).
static func install() -> void:
	uninstall()
	for pair: Array in [["ru", RU, EN], ["en", EN, RU]]:
		var translation := GlyphTranslation.new()
		translation.locale = pair[0]
		var table: Dictionary = pair[1]
		for key: String in table:
			translation.table[key] = table[key]
		var own: Dictionary = pair[2]
		for key: String in own:
			translation.table[key] = key
		TranslationServer.add_translation(translation)
		installed.append(translation)


## Takes them out again: a translation written in script must not outlive the script engine (the
## TranslationServer is torn down after it, and freeing one then aborts the exit).
static func uninstall() -> void:
	for translation: Translation in installed:
		TranslationServer.remove_translation(translation)
	installed.clear()


## A table of messages whose button names are swapped for the device in use as they are read.
class GlyphTranslation extends Translation:
	var table: Dictionary = {}

	func _get_message(src_message: StringName, _context: StringName) -> StringName:
		var key := String(src_message)
		if not table.has(key):
			return &""
		var text: String = table[key]
		var pad: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"Pad") if Engine.get_main_loop() is SceneTree else null
		var device: StringName = pad.device if pad != null else &"pc"
		return StringName(Pad.glyphs(text, device))
