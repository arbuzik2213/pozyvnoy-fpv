class_name Lang
extends RefCounted
## Английский перевод. Русский — язык исходных строк.

const EN := {
	"СЛЕПАЯ ЗОНА": "BLIND ZONE", "Обучение": "Training", "Настройки": "Settings", "Авторы": "Credits", "В ПОЛЁТ": "FLY", "СТОРОНА": "SIDE", "БРИГАДА": "UNIT", "ДРОН": "DRONE", "ПОГОДА": "WEATHER",
	"Готово": "Done", "Закрыть": "Close", "Дальше": "Next", "%s · вылетов %d · опыт %d": "%s · sorties %d · XP %d", "Ветер %d м/с": "Wind %d m/s",
	"Управление: %s": "Controls: %s", "Графика: %s": "Graphics: %s", "Язык: Русский": "Language: English", "Лёгкий": "Easy", "Угол": "Angle", "Акро": "Acro",
	"Экономно": "Low", "Нормально": "Medium", "Красиво": "High", "Звук": "Sound", "Голос рации": "Radio voice", "Чувствительность": "Sensitivity", "Размер стиков": "Stick size", "Помехи": "Signal noise",
	"Отпустил стики, и дрон висит на месте": "Release the sticks and the drone hovers", "Сам выравнивается, газ держишь ты": "Self-levels, you hold throttle", "Как настоящий FPV, без помощи": "Real FPV, no help",
	"Ардения": "Ardenia", "Велгрот": "Velgroth", "Свои: зелёные и голубые повязки": "Friends: green and cyan armbands", "Свои: оранжевые и белые повязки": "Friends: orange and white armbands",
	"5-я бригада «Чёрный лес»": "5th Brigade \"Black Forest\"", "Полк дронов «Стрижи»": "Drone Regiment \"Swifts\"", "12-я горная «Перевал»": "12th Mountain \"Pass\"", "Штурмовая «Азимут»": "Assault \"Azimuth\"",
	"8-я бригада «Рубеж»": "8th Brigade \"Frontier\"", "Центр «Меридиан»": "Center \"Meridian\"", "Морской полк «Прибой»": "Marine Regiment \"Surf\"", "Десантная «Гроза»": "Airborne \"Storm\"",
	"Больше дронов на вылет.": "More drones per sortie.", "Связь держится дальше.": "Longer link range.", "Дольше живёт батарея.": "Longer battery life.", "Всего понемногу.": "A bit of everything.",
	"Шершень-7": "Hornet-7", "Молот-10": "Hammer-10", "Сова-9": "Owl-9", "Око-3": "Eye-3", "Ударный FPV, 7 дюймов. Быстрый и вёрткий.": "7-inch strike FPV. Fast and agile.", "Тяжёлый ударный. Медленнее, бьёт сильнее.": "Heavy strike. Slower, hits harder.",
	"Сбросник: три заряда, камера вниз, возвращается.": "Bomber: three charges, returns home.", "Разведчик: зум, метки, сам держит место.": "Recon: zoom, marks, holds position.",
	"Ясно": "Clear", "Ветер, облачно": "Windy", "Дождь": "Rain", "Туман": "Fog", "Закат": "Dusk",
	"Солдат": "Private", "Старший солдат": "Private First Class", "Младший сержант": "Corporal", "Сержант": "Sergeant", "Старшина": "Master Sergeant", "Лейтенант": "Lieutenant", "Капитан": "Captain",
	"Уничтожено техники: %d": "Vehicles destroyed: %d", "Поставлено меток: %d": "Targets marked: %d", "Опыт: %+d": "XP: %+d", "Звание: %s": "Rank: %s",
	"Вылет окончен": "Sortie over", "Вернулся на точку": "Back at base", "Дроны кончились": "Out of drones", "Пострадали мирные. Тебя отстранили.": "Civilians were hurt. You are suspended.", "Огонь по своим. Тебя отстранили.": "Friendly fire. You are suspended.",
	"Меню": "Menu", "Рация": "Radio", "Взлёт": "Take off", "Сброс": "Drop", "Метка": "Mark", "Зум": "Zoom", "Камера +": "Camera +", "Камера −": "Camera −", "Дай цель": "Give target", "Где РЭБ?": "Where's jammer?", "Арта по метке": "Artillery on mark", "Домой": "Go home",
	"Поражено: %d   Меток: %d\nБортов: %d": "Kills: %d   Marks: %d\nDrones: %d", "Пропустить обучение": "Skip training", "ВЫШЕ": "UP", "НИЖЕ": "DOWN", "ГАЗ": "THROTTLE", "ВПЕРЁД": "FORWARD", "НАЗАД": "BACK",
	"Частота: %d кадров": "Frame rate: %d", "Счётчик FPS: да": "FPS counter: on", "Счётчик FPS: нет": "FPS counter: off",
	"КАРТА": "MAP", "Дельта полей": "Field Delta", "Поля, село, микрорайон": "Fields, village, district", "Лесной хребет": "Forest Ridge", "Холмы и еловые леса": "Hills and spruce forest", "Сухая степь": "Dry Steppe", "Открыто и жарко, укрытий мало": "Open and hot, little cover", "Белая зима": "White Winter", "Снег, большой город": "Snow, big city",
	"После боя": "After Battle", "Костёр": "Campfire", "Ночная смена": "Night Shift", "Тишина": "Silence", "Мои песни": "My songs", "НАСТРОЙКА": "TUNING", "ГРОМКОСТЬ": "VOLUME", "ВКЛ": "ON", "ПЕСНЯ": "NEXT", "‹  К столу": "‹  Back to desk", "Выбери MP3": "Choose MP3", "Добавлено песен: %d. Они на волне 105.6": "Songs added: %d. Tune to 105.6", "Не получилось: нужен файл MP3 или OGG": "Failed: an MP3 or OGG file is needed", "На этом устройстве выбор файлов недоступен": "File picker is not available on this device",
	"Снять очки": "Goggles off", "НАДЕТЬ ОЧКИ": "GOGGLES ON", "Закончить вылет": "End sortie", "Точно закончить вылет?": "End the sortie?", "Нет, летим": "No, keep flying", "Да, выйти": "Yes, quit", "‹  Положить": "‹  Put down", "Борт сбит. Надень очки: ждёт следующий, осталось %d": "Drone lost. Goggles on for the next one, %d left", "Дрон на земле. Очки сняты.": "Drone on the ground. Goggles off.", "Дрон висит. Высота %d м, %.2f В на банку, до дома %d м": "Drone hovering. Altitude %d m, %.2f V per cell, %d m to home",
	"Искра-5": "Spark-5", "Нить-8": "Thread-8", "Ястреб": "Hawk", "Лёгкий и самый быстрый. Заряд слабый.": "Light and the fastest. Weak charge.", "На оптоволокне: помех и РЭБ не боится, катушка 2 км.": "Fiber optic: immune to jamming, 2 km spool.", "Перехватчик: догоняет чужие дроны, подрывается рядом.": "Interceptor: chases drones, detonates nearby.", "Операций: %d": "Operations: %d", "Отлетела лопасть! Тянет слабее.": "A blade came off! Less thrust.", "Сломана антенна, связь хуже.": "Antenna broken, weaker link.", "Разбита камера.": "Camera cracked.", "Отвалился заряд. Удар будет без взрыва.": "The charge fell off.", "Выруби РЭБ, из-за него сыплет видео": "Take out the jammer", "Над нами чужой разведчик. Тарань его": "Enemy scout drone above. Ram it", "Отвези лекарства: зависни над меткой": "Deliver medicine: hover over the mark", "Сними базу на видео, держись рядом 14 секунд": "Film the base, stay close for 14 seconds", "Колонна на дороге. Бей головную, остальные встанут": "Convoy on the road. Hit the lead vehicle", "Патруль в городе. Сними его, но осторожно: вокруг мирные": "Patrol in the city. Careful, civilians around",
	"Штурм дома  %d%%   свои %d  чужие %d": "Building assault  %d%%   ours %d  theirs %d", "Где штурм?": "Where's assault?", "Разжалован: %s → %s": "Demoted: %s → %s", "Выговор в личное дело.": "Official reprimand.", "Ты куда смотришь?! Там люди живут! Старики, бабушки! Позор!": "Where are you looking?! People live there! Old folks! Shame!", "Опять по мирным?! Ты оператор или кто?! Стыдно за тебя всей бригаде!": "Civilians again?! The whole brigade is ashamed of you!", "Хватит! Ещё раз увижу такое, пойдёшь картошку чистить до конца службы!": "Enough! Once more and you peel potatoes till the end of service!",
	"Гружу модели": "Loading models", "Строю карту": "Building the map", "Расставляю людей и технику": "Placing units",
	"Нажми «Взлёт» справа. Дрон сам поднимется и зависнет.": "Press Take off on the right. The drone rises and hovers.", "Левый стик вверх. Поднимись до 15 метров.": "Left stick up. Climb to 15 metres.", "Левый стик вправо или влево. Развернись на месте.": "Left stick sideways. Turn around.",
	"Правый стик вверх. Лети вперёд.": "Right stick up. Fly forward.", "Отпусти оба стика. Дрон сам остановится.": "Release both sticks. The drone stops.", "Долети до жёлтого круга. Можно двумя стиками сразу.": "Fly to the yellow ring. Use both sticks at once.",
	"Последнее. Врежься в оранжевую бочку: сверху подойди и левым стиком вниз.": "Last one. Hit the orange barrel: fly over it and left stick down.", "Готово, ты умеешь летать. Дальше карта открыта, лети куда хочешь.": "Done, you can fly. The map is open, go anywhere.",
	"Связь слабеет с расстоянием, за домами и рядом с РЭБ.": "The link fades with distance, behind buildings and near jammers.", "Сверху броня тоньше: заходи на технику с неба.": "Armour is thinner on top: attack from above.", "Ниже 3.5 вольта на банку пора заканчивать вылет.": "Below 3.5 volts per cell it is time to end the sortie.",
	"Зависший дрон сбивают за секунды. Не стой на месте.": "A hovering drone is shot down in seconds. Keep moving.", "Ветер сильнее на высоте, у земли тише.": "Wind is stronger up high and calm near the ground.", "В селе и городе живут люди. Смотри, куда летишь.": "People live in the village and the city. Watch where you fly.",
}

static func apply(l: String) -> void:
	if not TranslationServer.get_loaded_locales().has("en"):
		var t := Translation.new()
		t.locale = "en"
		for k in EN:
			t.add_message(k, EN[k])
		TranslationServer.add_translation(t)
		# без русской таблицы Godot откатывается на английский
		var r := Translation.new()
		r.locale = "ru"
		for k in EN:
			r.add_message(k, k)
		TranslationServer.add_translation(r)
	TranslationServer.set_locale(l)
