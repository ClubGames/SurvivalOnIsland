@tool
class_name Items
extends RefCounted
## Предметы, оружие, таблицы лута и ассортимент торговцев

## stack — размер стопки в слоте; wear — слот одежды (head/chest/legs) и protect — доля поглощаемого урона;
## deploy — размещаемый объект; tool — инструмент добычи (см. WEAPONS.gather)
const ITEMS := {
	# --- валюта и ресурсы ---
	"scrap": {"name": "Ржавые компоненты", "icon": "⚙", "desc": "Главная валюта острова. Нужны для торговли, изучения чертежей и верстаков.", "price": 1.0, "stack": 1000},
	"wood": {"name": "Дерево", "icon": "≡", "desc": "Добывается из деревьев и пальм топором или булыжником. Топливо для печи.", "price": 0.1, "stack": 1000},
	"stones": {"name": "Камни", "icon": "◒", "desc": "Добываются из каменных глыб киркой или булыжником.", "price": 0.1, "stack": 1000},
	"metal_ore": {"name": "Металлическая руда", "icon": "◘", "desc": "Переплавьте в печи, чтобы получить металлические фрагменты.", "price": 0.3, "stack": 1000},
	"sulfur_ore": {"name": "Серная руда", "icon": "◙", "desc": "Переплавьте в печи, чтобы получить серу.", "price": 0.3, "stack": 1000},
	"metal_frag": {"name": "Металлические фрагменты", "icon": "▪", "desc": "Основной материал для оружия, инструментов и патронов.", "price": 0.6, "stack": 1000},
	"sulfur": {"name": "Сера", "icon": "✦", "desc": "Вместе с углём идёт на порох.", "price": 0.5, "stack": 1000},
	"charcoal": {"name": "Древесный уголь", "icon": "■", "desc": "Остаётся в печи, когда горят дрова. Нужен для пороха.", "price": 0.2, "stack": 1000},
	"gunpowder": {"name": "Порох", "icon": "⁂", "desc": "Начинка для патронов.", "price": 1.0, "stack": 1000},
	"hide": {"name": "Шкура", "icon": "▰", "desc": "Снимается с убитых животных. Идёт на куртку из шкур, спальник и верёвки.", "price": 1.5, "stack": 100},
	"cloth": {"name": "Ткань", "icon": "▒", "desc": "Собирается с кустов дикого хлопка. Бинты, одежда, верёвки.", "price": 0.5, "stack": 1000},
	# --- топливо для ламп (0.18): живица хвойных → скипидар в печи; жир с разделки; вместе — ламповое масло ---
	"fat": {"name": "Животный жир", "icon": "◌", "desc": "Срезается при разделке туш и рыбы. Вытопленный жир — основа лампового масла.", "price": 1.2, "stack": 100},
	"resin": {"name": "Смола", "icon": "◕", "desc": "Живица хвойных деревьев. Янтарные потёки на стволах елей и на старых пнях в лесах, горах и снегах собираются руками (E), иногда смола выступает при рубке. В печи перегоняется в скипидар.", "price": 0.8, "stack": 100},
	"turpentine": {"name": "Скипидар", "icon": "◭", "desc": "Перегнан из смолы в печи. Вместе с животным жиром идёт на ламповое масло.", "price": 2.0, "stack": 50},
	"lamp_oil": {"name": "Ламповое масло", "icon": "◮", "desc": "Вытопленный жир, разбавленный скипидаром: горит ровно и почти без копоти. Топливо для масляной лампы и настенных светильников.", "price": 3.0, "stack": 50},
	# --- нефть и бензин (0.28): нефть из чёрных луж в пустыне, на пляжах и равнинах (или с качалки), перегонка — в перегонном кубе ---
	"crude_oil": {"name": "Нефть", "icon": "●", "desc": "Густая чёрная жижа из нефтяных выходов — чёрных луж в пустыне, на пляжах и равнинах. Ещё её качает нефтекачалка. Сама по себе не горит как надо: перегоните её в бензин в перегонном кубе.", "price": 3.0, "stack": 50},
	"gasoline": {"name": "Бензин", "icon": "⛽", "desc": "Топливо для машины, мотоцикла и моторной лодки. Берётся из инвентаря водителя или из багажника, когда кончается в баке. Одной канистры хватает машине на 1,5 минуты полного газа, мотоциклу — на 2,5, моторке — на 2.", "price": 8.0, "stack": 50},
	# --- компоненты ---
	"rope": {"name": "Верёвка", "icon": "∞", "desc": "Компонент для брони и построек. Ценится у жителей.", "price": 6.0, "stack": 50},
	"gears": {"name": "Шестерёнки", "icon": "✲", "desc": "Компонент для сложного оружия.", "price": 10.0, "stack": 50},
	"pipe": {"name": "Металлическая труба", "icon": "║", "desc": "Компонент для огнестрельного оружия.", "price": 12.0, "stack": 50},
	"engine": {"name": "Двигатель", "icon": "⚙", "desc": "Бензиновый мотор, собранный из труб, пружин и шестерёнок. Сердце машины, мотоцикла и нефтекачалки.", "price": 120.0, "stack": 5},
	"spring": {"name": "Пружина", "icon": "§", "desc": "Компонент для огнестрельного оружия.", "price": 12.0, "stack": 50},
	"watch": {"name": "Золотые часы", "icon": "◷", "desc": "Ценная вещь: можно продать. Пока часы в инвентаре, на экране видно точное время.", "price": 35.0, "stack": 10},
	"wristwatch": {"name": "Часы", "icon": "◴", "desc": "Самодельные наручные часы. Пока они в инвентаре, на экране видно точное время; без часов — только время суток на глаз.", "price": 10.0, "stack": 5},
	# --- ключ-карты монументов: зелёная → синяя → красная ---
	"keycard_green": {"name": "Зелёная ключ-карта", "icon": "▭", "desc": "Открывает стальную дверь с зелёной полосой — серверную радиовышки (нужно питание от генератора). Карта одноразовая.", "price": 15.0, "stack": 5},
	"keycard_blue": {"name": "Синяя ключ-карта", "icon": "▭", "desc": "Открывает стальную дверь с синей полосой — оружейную военного блокпоста. Карта одноразовая.", "price": 30.0, "stack": 5},
	"keycard_red": {"name": "Красная ключ-карта", "icon": "▭", "desc": "Открывает стальную дверь с красной полосой — казну главаря бандитов. Карта одноразовая.", "price": 50.0, "stack": 5},
	# --- еда и медицина ---
	"bandage": {"name": "Бинт", "icon": "✚", "desc": "Восстанавливает 25 здоровья.", "use": {"hp": 25}, "price": 6.0, "stack": 10},
	"medkit": {"name": "Аптечка", "icon": "✙", "desc": "Восстанавливает 70 здоровья.", "use": {"hp": 70}, "price": 30.0, "stack": 3},
	"canned": {"name": "Консервы", "icon": "▣", "desc": "Сытость +40.", "use": {"food": 40}, "price": 8.0, "stack": 10},
	"coconut": {"name": "Кокос", "icon": "●", "desc": "Растут в кроне пальм: срубите пальму — кокосы упадут на землю. Иногда лежат под пальмами. Сытость +12, жажда +15.", "use": {"food": 12, "water": 15}, "price": 3.0, "stack": 10},
	"berries": {"name": "Ягоды", "icon": "❀", "desc": "Сытость +8, жажда +4.", "use": {"food": 8, "water": 4}, "price": 2.0, "stack": 20},
	"mushroom": {"name": "Грибы", "icon": "♣", "desc": "Растут в лесу у деревьев. Сытость +10, жажда +3.", "use": {"food": 10, "water": 3}, "price": 2.0, "stack": 20},
	"fish": {"name": "Жареная рыба", "icon": "◆", "desc": "Пожаренное рыбное филе. Сытость +35.", "use": {"food": 35}, "price": 7.0, "stack": 10},
	"raw_fish": {"name": "Сырая рыба", "icon": "◇", "desc": "Улов с удочки. Целиком рыба не жарится: разделайте её (кнопка «Разделать» в инвентаре; нужен булыжник, топор, мачете или меч) и пожарьте филе. Съесть сырой можно, но легко отравиться.", "use": {"food": 6}, "raw": 0.7, "price": 2.0, "stack": 20},
	"radio_tubes": {"name": "Радиолампы", "icon": "◍", "desc": "Запасные лампы для военного передатчика, бережно уложенные в вату. С ними передатчик на радиовышке снова сможет позвать на помощь.", "price": 10.0, "stack": 1},
	"fish_meat": {"name": "Рыбное филе", "icon": "◈", "desc": "Получается при разделке рыбы. Пожарьте на костре или в печи — сырое легко отравляет.", "use": {"food": 8}, "raw": 0.6, "price": 1.5, "stack": 20},
	"raw_meat": {"name": "Сырое мясо", "icon": "◖", "desc": "Добыча охотника: срезается при разделке туши. Пожарьте на костре или в печи — от сырого мяса почти наверняка отравитесь.", "use": {"food": 8}, "raw": 0.75, "price": 2.0, "stack": 20},
	"cooked_meat": {"name": "Жареное мясо", "icon": "◗", "desc": "Сытость +45, здоровье +5.", "use": {"food": 45, "hp": 5}, "price": 8.0, "stack": 20},
	"banana": {"name": "Бананы", "icon": "☾", "desc": "Гроздья висят на банановых растениях в джунглях — подойдите и соберите (E); через 10 минут вызревает новая. Сытость +14, жажда +6.", "use": {"food": 14, "water": 6}, "price": 2.5, "stack": 20},
	"cactus_fruit": {"name": "Плод кактуса", "icon": "❁", "desc": "Сочный плод опунции: краснеет на макушках и «руках» кактусов в пустыне, собирается руками (E). Жажда +16, сытость +4.", "use": {"food": 4, "water": 16}, "price": 2.5, "stack": 20},
	"pine_nuts": {"name": "Кедровые орехи", "icon": "⁘", "desc": "Шишки с орехами под заснеженными кедрами. Сытость +12 и немного согревают.", "use": {"food": 12}, "price": 3.0, "stack": 30},
	"herbs": {"name": "Целебные травы", "icon": "❦", "desc": "Растут на горных лугах и равнинах. Здоровье +6, снимают отравление и тошноту.", "use": {"hp": 6, "cure": true}, "price": 4.0, "stack": 20},
	"water": {"name": "Бутылка воды", "icon": "▼", "desc": "Жажда +45.", "use": {"water": 45}, "price": 5.0, "stack": 10},
	# --- фермерство (0.22): семена, урожай, блюда, удобрения, ведро ---
	"seed_potato": {"name": "Семенной картофель", "icon": "•", "desc": "Посадите в грядку: возьмите в руки и нажмите ЛКМ, глядя на грядку, или откройте грядку (E). Лучше всего растёт весной. Урожай — картофель.", "seed": "potato", "price": 3.0, "stack": 50},
	"seed_corn": {"name": "Семена кукурузы", "icon": "•", "desc": "Посадите в грядку. Любит тепло и лето, много пьёт. Урожай — початки кукурузы.", "seed": "corn", "price": 3.0, "stack": 50},
	"seed_pumpkin": {"name": "Семена тыквы", "icon": "•", "desc": "Посадите в грядку. Растёт долго, пьёт больше всех, лучше всего — осенью. Урожай — тыквы.", "seed": "pumpkin", "price": 4.0, "stack": 50},
	"seed_berry": {"name": "Черенок ягодного куста", "icon": "•", "desc": "Посадите в грядку. Быстро растёт, любит лето. Урожай — ягоды.", "seed": "berry", "price": 3.0, "stack": 50},
	"seed_cotton": {"name": "Семена хлопка", "icon": "•", "desc": "Посадите в грядку. Теплолюбив, пьёт мало. Урожай — ткань из хлопковых коробочек.", "seed": "cotton", "price": 3.0, "stack": 50},
	"seed_flax": {"name": "Семена льна", "icon": "•", "desc": "Посадите в грядку. Не боится прохлады, лучше растёт весной. Урожай — льняное волокно для верёвок.", "seed": "flax", "price": 3.0, "stack": 50},
	"seed_herbs": {"name": "Семена целебных трав", "icon": "•", "desc": "Посадите в грядку. Самые быстрые и неприхотливые, растут даже зимой. Урожай — целебные травы.", "seed": "herbs", "price": 3.0, "stack": 50},
	"seed_healberry": {"name": "Черенок целебной малины", "icon": "•", "desc": "Гибрид ягодного куста и целебных трав: появляется, когда они цветут по соседству. Урожай — целебная малина.", "seed": "healberry", "price": 12.0, "stack": 50},
	"seed_sweetcorn": {"name": "Семена сахарной кукурузы", "icon": "•", "desc": "Гибрид кукурузы и тыквы: появляется, когда они цветут по соседству. Урожай — сладкие сочные початки.", "seed": "sweetcorn", "price": 12.0, "stack": 50},
	"seed_silkcotton": {"name": "Семена шёлкового хлопка", "icon": "•", "desc": "Гибрид хлопка и льна: появляется, когда они цветут по соседству. Даёт и ткань, и льняное волокно.", "seed": "silkcotton", "price": 12.0, "stack": 50},
	"potato": {"name": "Картофель", "icon": "●", "desc": "Урожай с грядки. Сырой — сытость +8, но можно отравиться: испеките в костре или печи.", "use": {"food": 8}, "raw": 0.25, "price": 2.0, "stack": 30},
	"corn": {"name": "Кукуруза", "icon": "♠", "desc": "Початок с грядки. Сытость +10, жажда +2. Жареная на костре сытнее.", "use": {"food": 10, "water": 2}, "price": 2.0, "stack": 30},
	"pumpkin": {"name": "Тыква", "icon": "●", "desc": "Тяжёлая и сочная. Сытость +16, жажда +10. Испечённая в печи или костре — сытная еда на весь день.", "use": {"food": 16, "water": 10}, "price": 4.0, "stack": 10},
	"flax_fiber": {"name": "Льняное волокно", "icon": "≈", "desc": "Урожай льна. Скручивается в верёвку (вкладка «Ресурсы»).", "price": 0.8, "stack": 100},
	"heal_berry": {"name": "Целебная малина", "icon": "❀", "desc": "Гибрид ягод и трав. Здоровье +12, сытость +8, жажда +6, снимает отравление и тошноту.", "use": {"hp": 12, "food": 8, "water": 6, "cure": true}, "price": 5.0, "stack": 20},
	"sweet_corn": {"name": "Сахарная кукуруза", "icon": "♠", "desc": "Гибрид кукурузы и тыквы: сладкая и сочная, можно есть сырой. Сытость +15, жажда +8.", "use": {"food": 15, "water": 8}, "price": 4.0, "stack": 30},
	"baked_potato": {"name": "Печёная картошка", "icon": "●", "desc": "Картофель, испечённый в углях. Сытость +30, здоровье +4.", "use": {"food": 30, "hp": 4}, "price": 5.0, "stack": 20},
	"grilled_corn": {"name": "Жареная кукуруза", "icon": "♠", "desc": "Початок, зажаренный на костре. Сытость +28, жажда +2.", "use": {"food": 28, "water": 2}, "price": 5.0, "stack": 20},
	"baked_pumpkin": {"name": "Печёная тыква", "icon": "●", "desc": "Мягкая сладкая тыква из печи. Сытость +40, жажда +12, здоровье +6.", "use": {"food": 40, "water": 12, "hp": 6}, "price": 9.0, "stack": 10},
	"veg_stew": {"name": "Овощное рагу", "icon": "◕", "desc": "Картошка, кукуруза и травы, тушённые на огне. Сытость +70, жажда +25, здоровье +15.", "use": {"food": 70, "water": 25, "hp": 15}, "price": 22.0, "stack": 5},
	"pumpkin_soup": {"name": "Тыквенный суп", "icon": "◕", "desc": "Горячий суп из печёной тыквы с травами. Сытость +55, жажда +35, здоровье +10, снимает отравление.", "use": {"food": 55, "water": 35, "hp": 10, "cure": true}, "price": 20.0, "stack": 5},
	"corn_bread": {"name": "Кукурузная лепёшка", "icon": "◒", "desc": "Лепёшка из толчёной кукурузы, испечённая у огня. Сытость +36. Не портится и удобна в дорогу.", "use": {"food": 36}, "price": 8.0, "stack": 20},
	"berry_mors": {"name": "Ягодный морс", "icon": "▼", "desc": "Ягоды, растолчённые в воде. Жажда +70, сытость +6.", "use": {"water": 70, "food": 6}, "price": 8.0, "stack": 10},
	"compost": {"name": "Компост", "icon": "◍", "desc": "Перепревшие остатки еды и растений. Удобрение: плодородие грядки +50% — растения растут быстрее и дают урожай лучше. Делается в компостере.", "fert": 0.5, "price": 2.0, "stack": 20},
	"manure": {"name": "Навоз", "icon": "◍", "desc": "Удобрение: плодородие грядки +35%. Остаётся при разделке оленя и кабана, продаётся у фермера в деревне.", "fert": 0.35, "price": 2.0, "stack": 20},
	"bucket": {"name": "Ведро", "icon": "◡", "desc": "Возьмите в руки и нажмите ЛКМ: у деревенского колодца или у бочки для дождя наберёте пресной воды, у моря — солёной. Полным ведром поливают грядку (ЛКМ на грядку).", "bucket": "empty", "price": 8.0},
	"bucket_fresh": {"name": "Ведро пресной воды", "icon": "◡", "desc": "Полейте грядку: ЛКМ, глядя на неё. Влажность +80%, смывает соль.", "bucket": "fresh", "price": 9.0},
	"bucket_salt": {"name": "Ведро морской воды", "icon": "◡", "desc": "Морская вода солёная: если полить ею грядку, растения начнут болеть и вянуть, пока соль не смоет дождь или пресная вода.", "bucket": "salt", "price": 8.0},
	# --- патроны ---
	"ammo_pistol": {"name": "Патроны (пистолет)", "icon": "•", "desc": "Для самодельного пистолета.", "price": 1.2, "ammo": true, "stack": 128},
	"ammo_shell": {"name": "Дробь", "icon": "◉", "desc": "Для двустволки.", "price": 2.5, "ammo": true, "stack": 64},
	"ammo_rifle": {"name": "Патроны (винтовка)", "icon": "▸", "desc": "Для винтовки.", "price": 2.5, "ammo": true, "stack": 64},
	"arrow": {"name": "Стрела", "icon": "➶", "desc": "Деревянная стрела с каменным наконечником. Для лука.", "price": 0.8, "ammo": true, "stack": 64},
	# --- одежда ---
	"burlap_hood": {"name": "Капюшон из мешковины", "icon": "◠", "desc": "Лёгкая защита головы.", "wear": "head", "protect": 0.08, "warm": 1.5, "price": 4.0},
	"helmet": {"name": "Самодельный шлем", "icon": "◓", "desc": "Шлем из металлолома.", "wear": "head", "protect": 0.18, "warm": 1.0, "price": 45.0},
	"burlap_shirt": {"name": "Рубаха из мешковины", "icon": "◫", "desc": "Лёгкая защита тела.", "wear": "chest", "protect": 0.1, "warm": 2.5, "price": 6.0},
	"wood_armor": {"name": "Деревянный нагрудник", "icon": "▥", "desc": "Доски, стянутые верёвкой.", "wear": "chest", "protect": 0.22, "warm": 1.0, "price": 25.0},
	"armor": {"name": "Самодельная броня", "icon": "⛨", "desc": "Металлические пластины на ремнях.", "wear": "chest", "protect": 0.35, "warm": 1.5, "price": 120.0},
	"quiver": {"name": "Колчан", "icon": "⫴", "desc": "Носится с собой: пока колчан в инвентаре, стрела накладывается на лук вдвое быстрее.", "price": 10.0},
	"hide_vest": {"name": "Куртка из шкур", "icon": "◩", "desc": "Тёплая и прочная одежда охотника.", "wear": "chest", "protect": 0.17, "warm": 7.0, "price": 14.0},
	"hide_hood": {"name": "Шапка из шкур", "icon": "◚", "desc": "Тёплая меховая шапка — для снегов и холодных ночей.", "wear": "head", "protect": 0.06, "warm": 4.0, "price": 10.0},
	"hide_pants": {"name": "Штаны из шкур", "icon": "◪", "desc": "Тёплые штаны охотника: держат тепло в снегах и защищают ноги.", "wear": "legs", "protect": 0.11, "warm": 4.5, "price": 12.0},
	"burlap_pants": {"name": "Штаны из мешковины", "icon": "◧", "desc": "Лёгкая защита ног.", "wear": "legs", "protect": 0.08, "warm": 2.5, "price": 6.0},
	# --- инструменты и оружие ---
	"rock": {"name": "Булыжник", "icon": "◍", "desc": "Первый инструмент выжившего: рубит дерево и колет камень. Медленно.", "weapon": true, "tool": true, "price": 1.0},
	"stone_hatchet": {"name": "Каменный топор", "icon": "⚒", "desc": "Рубит деревья вдвое быстрее булыжника.", "weapon": true, "tool": true, "price": 12.0},
	"stone_pickaxe": {"name": "Каменная кирка", "icon": "⛏", "desc": "Добывает камень и руду вдвое быстрее булыжника.", "weapon": true, "tool": true, "price": 12.0},
	"hatchet": {"name": "Топор", "icon": "⚒", "desc": "Металлический топор — лучший инструмент для дерева.", "weapon": true, "tool": true, "price": 40.0},
	"pickaxe": {"name": "Кирка", "icon": "⛏", "desc": "Металлическая кирка — лучший инструмент для руды.", "weapon": true, "tool": true, "price": 40.0},
	"flashlight": {"name": "Фонарик", "icon": "✧", "desc": "Возьмите в руки и нажмите F — светит далеко и ярко, в отличие от факела не гаснет и не изнашивается от света. Ударить им тоже можно, но слабо.", "weapon": true, "price": 20.0},
	"oil_lamp": {"name": "Масляная лампа", "icon": "♁", "desc": "Возьмите в руки — горит тёплым светом вокруг и чуть греет; F — погасить или зажечь. Расходует ламповое масло из инвентаря: одной порции хватает на 2 минуты. Светит во все стороны, но не так далеко, как фонарик.", "weapon": true, "price": 25.0},
	"torch": {"name": "Факел", "icon": "¡", "desc": "Освещает путь ночью. Волки не подходят к человеку с горящим факелом, а удар факелом поджигает зомби.", "weapon": true, "price": 3.0},
	"club": {"name": "Дубина", "icon": "╱", "desc": "Палка с ржавыми гвоздями.", "weapon": true, "price": 15.0},
	"machete": {"name": "Мачете", "icon": "⟋", "desc": "Быстрое и смертоносное.", "weapon": true, "price": 45.0},
	"sword": {"name": "Самодельный меч", "icon": "†", "desc": "Клинок, выкованный из металлолома. Бьёт сильнее мачете.", "weapon": true, "price": 70.0},
	"bow": {"name": "Лук", "icon": ")", "desc": "Тихое оружие охотника: выстрел не слышно издалека. Стреляет стрелами.", "weapon": true, "price": 30.0},
	"pistol": {"name": "Самодельный пистолет", "icon": "⌐", "desc": "Ненадёжный, но стреляет.", "weapon": true, "price": 90.0},
	"shotgun": {"name": "Двустволка", "icon": "═", "desc": "Разносит всё вблизи.", "weapon": true, "price": 170.0},
	"rifle": {"name": "Винтовка", "icon": "━", "desc": "Точная и дальнобойная.", "weapon": true, "price": 280.0},
	# --- модули для оружия (0.14): перетащите модуль на оружие в инвентаре, снять — в карточке оружия ---
	"att_silencer": {"name": "Глушитель", "icon": "⊏", "desc": "На дуло пистолета или винтовки. Выстрел тихий: нет вспышки, и банды с охраной не слышат стрельбу издалека.", "att": true, "price": 60.0},
	"att_laser": {"name": "Лазерный целеуказатель", "icon": "⌁", "desc": "Под ствол пистолета, двустволки или винтовки. Красная точка показывает, куда летит пуля; разброс при стрельбе от бедра меньше на 40%.", "att": true, "price": 45.0},
	"att_flashlight": {"name": "Оружейный фонарь", "icon": "✧", "desc": "Под ствол пистолета, двустволки или винтовки. F — включить свет, не убирая оружие.", "att": true, "price": 30.0},
	"att_holo": {"name": "Голографический прицел", "icon": "◎", "desc": "На пистолет или двустволку. С ним при прицеливании (ПКМ) картинка ближе, а разброс меньше.", "att": true, "price": 70.0},
	"att_extmag": {"name": "Увеличенный магазин", "icon": "▮", "desc": "Для пистолета и винтовки: в магазин входит в полтора раза больше патронов.", "att": true, "price": 50.0},
	# --- строительство ---
	"fishing_rod": {"name": "Удочка", "icon": "⌇", "desc": "ЛКМ, глядя на воду, — забросить. Когда поплавок уйдёт под воду, жмите ЛКМ ещё раз, чтобы подсечь. В глубокой воде, на рассвете и на закате клюёт чаще.", "rod": true, "price": 12.0},
	"building_plan": {"name": "План строительства", "icon": "▦", "desc": "Чертёж дома: фундаменты, стены, проёмы, перекрытия и лестницы. Детали ставятся из соломы за дерево.", "build": true, "price": 2.0},
	"hammer": {"name": "Киянка", "icon": "⚒", "desc": "Улучшает постройки до дерева, камня и металла, чинит, поворачивает и сносит их.", "weapon": true, "price": 8.0},
	"door_wood": {"name": "Деревянная дверь", "icon": "▯", "desc": "Ставится в дверной проём. Открывается клавишей E.", "build": true, "price": 30.0},
	"wall_spikes": {"name": "Колючки", "icon": "⋀", "desc": "Рама с заострёнными кольями. Ставится на землю (или на пол дома) поперёк прохода, [R] — повернуть. Ранит и сильно замедляет всех, кто в них полезет — мертвецов, зверей, бандитов и вас самих.", "build": true, "price": 25.0, "stack": 3},
	"lock": {"name": "Замок", "icon": "⊠", "desc": "Вешается на дверь: открыть её сможет только хозяин замка.", "build": true, "price": 12.0, "stack": 5},
	# --- размещаемое ---
	"box": {"name": "Деревянный ящик", "icon": "▤", "desc": "Хранилище на 18 ячеек. Возьмите в руки и нажмите ЛКМ, чтобы поставить.", "deploy": "box", "price": 15.0},
	"furnace": {"name": "Печь", "icon": "♨", "desc": "Плавит руду в фрагменты и серу. Топливо — дерево.", "deploy": "furnace", "price": 25.0},
	"workbench1": {"name": "Верстак ур. 1", "icon": "⊓", "desc": "Открывает рецепты 1-го уровня. Крафт и изучение чертежей — рядом с верстаком.", "deploy": "workbench1", "price": 40.0},
	"workbench2": {"name": "Верстак ур. 2", "icon": "⊔", "desc": "Открывает рецепты 2-го уровня.", "deploy": "workbench2", "price": 200.0},
	"campfire": {"name": "Костёр", "icon": "♨", "desc": "Жарит рыбу и мясо. Топливо — дерево в первом слоте. Ночью светит, а волки боятся огня и не подходят к горящему костру.", "deploy": "campfire", "price": 6.0},
	"cupboard": {"name": "Шкаф строителя", "icon": "▥", "desc": "Положите в него дерево, камень или металл — и все постройки в радиусе 25 м будут понемногу чиниться сами, расходуя материал своей детали. Деталь, по которой только что били, ждёт 12 с.", "deploy": "cupboard", "price": 30.0},
	"sleeping_bag": {"name": "Спальник", "icon": "▭", "desc": "Место возрождения: после смерти можно очнуться на нём, а не на берегу. Перезарядка 2 мин. Поднять — клавишей E.", "deploy": "sleeping_bag", "price": 10.0},
	"wall_lamp": {"name": "Настенный светильник", "icon": "☼", "desc": "Масляный фонарь на кронштейне. Возьмите в руки и наведите на стену дома, скалу или стену постройки — вешается только на отвесную поверхность. Заправьте ламповым маслом и зажгите (E). Одной порции хватает на 3 минуты.", "deploy": "wall_lamp", "price": 30.0},
	"bed": {"name": "Кровать", "icon": "▬", "desc": "Место возрождения с короткой перезарядкой (1 мин). Поднять — клавишей E.", "deploy": "bed", "price": 45.0},
	"planter": {"name": "Грядка", "icon": "▦", "desc": "Короб с землёй на 4 растения. Поставьте на солнце, сажайте семена, поливайте и удобряйте; [E] — окно грядки. Бочка для дождя рядом поливает сама.", "deploy": "planter", "price": 20.0},
	"composter": {"name": "Компостер", "icon": "▥", "desc": "Положите в него остатки еды, ягоды, грибы, рыбу и урожай — со временем они превратятся в компост.", "deploy": "composter", "price": 12.0},
	# --- 0.20: погода и море ---
	"rain_barrel": {"name": "Бочка для дождя", "icon": "◘", "desc": "Ставится под открытым небом: в дождь и грозу набирает бутылки чистой воды (до 4), в тумане — понемногу росу. Под крышей не наполняется.", "deploy": "rain_barrel", "price": 20.0},
	"raft": {"name": "Плот", "icon": "▦", "desc": "Брёвна, связанные верёвкой. Возьмите в руки и наведите на воду поглубже — плот спустится на воду. E — сесть, W/S — грести, A/D — поворот, E — сойти, Tab — груз (4 ячейки). Медленный, а в шторм вдали от берега волны разбивают его.", "deploy": "raft", "price": 60.0},
	"motor_boat": {"name": "Моторная лодка", "icon": "⛴", "desc": "Металлическая лодка с подвесным мотором: втрое быстрее плота, крепче и вмещает 8 ячеек груза. Мотор работает на ламповом масле (70 с полного хода), скипидаре (40 с) или бензине (2 минуты) — топливо берётся из вашего инвентаря. Без топлива — на вёслах.", "deploy": "motor_boat", "price": 400.0},
	# --- 0.28: транспорт и нефть ---
	"motorbike": {"name": "Мотоцикл", "icon": "🏍", "desc": "Лёгкий и самый быстрый: до 70 км/ч, крутые повороты, наклоняется в вираж. Возьмите в руки и поставьте на землю. E — сесть, W/S — газ и задний ход, A/D — руль, пробел — тормоз, R — сигнал, C — вид, Tab — сумка (2 ячейки). Фара включается сама в темноте. Ездит на бензине, при сильном ударе водителю больно. Чинится киянкой за металлолом.", "deploy": "motorbike", "price": 900.0},
	"car": {"name": "Пикап", "icon": "🚙", "desc": "Самодельный внедорожник: крепкий, с кузовом на 12 ячеек — возить добычу и стройматериалы. До 60 км/ч. Возьмите в руки и поставьте на землю. E — сесть, W/S — газ и задний ход, A/D — руль, пробел — тормоз, R — гудок, C — вид, Tab — кузов. Фары включаются сами в темноте. Ездит на бензине. Чинится киянкой за металлолом.", "deploy": "car", "price": 1600.0},
	"refinery": {"name": "Перегонный куб", "icon": "⚗", "desc": "Бак на кирпичной топке с медным змеевиком. Дрова — в слот топлива, нефть — в остальные; зажгите, и раз в 4 секунды порция нефти превращается в канистру бензина (полено на порцию, остаётся уголь).", "deploy": "refinery", "price": 60.0},
	"pumpjack": {"name": "Нефтекачалка", "icon": "⛏", "desc": "Качает нефть сама, без топлива: раз в 40 секунд по порции, пока есть место (6 ячеек). Ставится только у нефтяного выхода — чёрной лужи.", "deploy": "pumpjack", "price": 250.0},
}

## gather — добыча за удар: wood (деревья) и ore (камни/руда)
const WEAPONS := {
	# баланс 0.13: инструменты бьют слабее оружия, мачете — быстрое, меч — тяжёлый и самый сильный в ближнем бою;
	# огнестрел: пистолет — темп, двустволка — вблизи, винтовка — один выстрел в корпус валит бандита
	"fists": {"name": "Кулаки", "melee": true, "damage": 8.0, "range": 2.0, "rate": 0.55},
	"rock": {"name": "Булыжник", "melee": true, "damage": 11.0, "range": 2.0, "rate": 0.8, "gather": {"wood": 10, "ore": 10}},
	"stone_hatchet": {"name": "Каменный топор", "melee": true, "damage": 15.0, "range": 2.3, "rate": 0.8, "gather": {"wood": 25, "ore": 6}},
	"stone_pickaxe": {"name": "Каменная кирка", "melee": true, "damage": 15.0, "range": 2.3, "rate": 0.9, "gather": {"wood": 6, "ore": 25}},
	"hatchet": {"name": "Топор", "melee": true, "damage": 22.0, "range": 2.4, "rate": 0.75, "gather": {"wood": 45, "ore": 8}},
	"pickaxe": {"name": "Кирка", "melee": true, "damage": 22.0, "range": 2.4, "rate": 0.85, "gather": {"wood": 8, "ore": 45}},
	"club": {"name": "Дубина", "melee": true, "damage": 21.0, "range": 2.5, "rate": 0.65, "gather": {"wood": 4, "ore": 2}},
	"machete": {"name": "Мачете", "melee": true, "damage": 29.0, "range": 2.5, "rate": 0.5, "gather": {"wood": 10, "ore": 2}},
	"flashlight": {"name": "Фонарик", "melee": true, "damage": 10.0, "range": 2.2, "rate": 0.6},
	"torch": {"name": "Факел", "melee": true, "damage": 12.0, "range": 2.3, "rate": 0.7, "fire": 3.5},
	"hammer": {"name": "Киянка", "melee": true, "damage": 9.0, "range": 2.4, "rate": 0.55},
	"oil_lamp": {"name": "Масляная лампа", "melee": true, "damage": 7.0, "range": 2.0, "rate": 0.7},
	"sword": {"name": "Самодельный меч", "melee": true, "damage": 52.0, "range": 2.8, "rate": 0.8, "gather": {"wood": 10, "ore": 2}},
	"bow": {"name": "Лук", "melee": false, "damage": 45.0, "range": 80.0, "rate": 0.9, "mag": 1, "reload": 0.8, "ammo": "arrow", "spread": 0.008, "pellets": 1, "auto": false, "silent": true},
	"pistol": {"name": "Самодельный пистолет", "melee": false, "damage": 24.0, "range": 70.0, "rate": 0.28, "mag": 10, "reload": 1.8, "ammo": "ammo_pistol", "spread": 0.02, "pellets": 1, "auto": false},
	"shotgun": {"name": "Двустволка", "melee": false, "damage": 15.0, "range": 28.0, "rate": 0.8, "mag": 2, "reload": 2.4, "ammo": "ammo_shell", "spread": 0.08, "pellets": 8, "auto": false},
	"rifle": {"name": "Винтовка", "melee": false, "damage": 90.0, "range": 250.0, "rate": 1.25, "mag": 5, "reload": 2.6, "ammo": "ammo_rifle", "spread": 0.003, "pellets": 1, "auto": false},
}

## Прочность (0.13): сколько износа выдерживает вещь. Инструменты и холодное оружие теряют 1 за удар,
## огнестрел и лук — 1 за выстрел, факел — 1 в секунду горения, удочка — 1 за заброс,
## одежда — сколько урона она поглотила. На нуле вещь ломается. Чинят у верстака.
const DURABILITY := {
	"rock": 90, "stone_hatchet": 160, "stone_pickaxe": 160, "hatchet": 360, "pickaxe": 360, "hammer": 400,
	"torch": 480, "flashlight": 300, "club": 150, "machete": 260, "sword": 320, "bow": 180, "pistol": 220, "shotgun": 140, "rifle": 200,
	"fishing_rod": 80,
	"burlap_hood": 100, "burlap_shirt": 100, "burlap_pants": 100, "hide_vest": 220, "hide_hood": 150, "hide_pants": 200, "oil_lamp": 400, "wood_armor": 250, "helmet": 300, "armor": 400,
}

static func has_dur(id: String) -> bool:
	return DURABILITY.has(id)

static func max_dur(id: String) -> float:
	return float(DURABILITY.get(id, 0))

## Текущая прочность стопки (нет поля — новая вещь, полная прочность)
static func dur_of(s) -> float:
	if s == null or not DURABILITY.has(String(s["id"])):
		return 0.0
	return float(s.get("dur", DURABILITY[String(s["id"])]))

## Доля прочности 0..1 (для полосок в слотах); -1 — у вещи нет прочности
static func dur_frac(s) -> float:
	if s == null or not DURABILITY.has(String(s["id"])):
		return -1.0
	return clampf(dur_of(s) / max_dur(String(s["id"])), 0.0, 1.0)

## Модули для оружия: slot — место на оружии (на каждое место — один модуль), guns — на что встают.
## В слоте оружия модули лежат в поле att: {место: id модуля}
const ATTACH := {
	"att_silencer": {"slot": "muzzle", "guns": ["pistol", "rifle"]},
	"att_laser": {"slot": "under", "guns": ["pistol", "shotgun", "rifle"]},
	"att_flashlight": {"slot": "under", "guns": ["pistol", "shotgun", "rifle"]},
	"att_holo": {"slot": "sight", "guns": ["pistol", "shotgun"]},
	"att_extmag": {"slot": "mag", "guns": ["pistol", "rifle"]},
}
const ATT_SLOT_NAMES := {"muzzle": "Дуло", "under": "Под стволом", "sight": "Прицел", "mag": "Магазин"}

static func is_att(id: String) -> bool:
	return ATTACH.has(id)

static func can_attach(gun: String, att: String) -> bool:
	return ATTACH.has(att) and (ATTACH[att]["guns"] as Array).has(gun)

## Модули на оружии в слоте s: {место: id}
static func att_of(s) -> Dictionary:
	if s == null or not (s is Dictionary) or not s.has("att"):
		return {}
	return s["att"]

static func has_att(s, att: String) -> bool:
	return att_of(s).values().has(att)

## Вместимость магазина с учётом увеличенного магазина
static func mag_of(s) -> int:
	if s == null or not WEAPONS.has(String(s["id"])) or WEAPONS[String(s["id"])]["melee"]:
		return 0
	var m := int(WEAPONS[String(s["id"])]["mag"])
	if has_att(s, "att_extmag"):
		m = int(ceil(m * 1.5))
	return m

const TABLES := {
	"common": [["bandage", 10, 1, 2], ["canned", 10, 1, 2], ["water", 10, 1, 2], ["rope", 6, 1, 2], ["gears", 4, 1, 1],
		["ammo_pistol", 6, 4, 10], ["ammo_shell", 3, 2, 5], ["club", 2, 1, 1], ["berries", 4, 2, 4], ["cloth", 8, 5, 15],
		["metal_frag", 8, 10, 30], ["pipe", 3, 1, 1], ["spring", 3, 1, 1], ["wood", 5, 30, 80], ["stone_hatchet", 1, 1, 1], ["burlap_shirt", 2, 1, 1], ["flashlight", 3, 1, 1]],
	"rare": [["medkit", 8, 1, 1], ["gasoline", 4, 1, 2], ["ammo_pistol", 10, 8, 16], ["ammo_shell", 8, 4, 8], ["ammo_rifle", 6, 4, 10],
		["machete", 4, 1, 1], ["pistol", 4, 1, 1], ["shotgun", 2, 1, 1], ["rifle", 1, 1, 1], ["watch", 4, 1, 1], ["armor", 2, 1, 1],
		["pipe", 6, 1, 2], ["spring", 6, 1, 2], ["gears", 5, 1, 2], ["metal_frag", 8, 30, 70], ["gunpowder", 5, 10, 30], ["helmet", 2, 1, 1],
		["att_flashlight", 3, 1, 1], ["att_laser", 2, 1, 1], ["att_extmag", 2, 1, 1], ["att_silencer", 1, 1, 1], ["att_holo", 1, 1, 1]],
	# бочки: всякая мелочь
	"junk": [["cloth", 12, 3, 10], ["crude_oil", 5, 2, 4], ["wood", 10, 20, 50], ["metal_frag", 10, 5, 15], ["rope", 6, 1, 1], ["water", 8, 1, 1],
		["canned", 5, 1, 1], ["berries", 5, 2, 3], ["bandage", 5, 1, 1], ["ammo_pistol", 3, 2, 5], ["spring", 1, 1, 1], ["gears", 1, 1, 1]],
	"bandit": [["arrow", 12, 4, 12], ["bandage", 8, 1, 2], ["canned", 6, 1, 1], ["water", 6, 1, 1],
		["rope", 6, 1, 2], ["watch", 2, 1, 1], ["machete", 1, 1, 1], ["bow", 2, 1, 1], ["sword", 1, 1, 1], ["cloth", 6, 5, 12],
		["gunpowder", 3, 5, 15], ["metal_frag", 6, 10, 25], ["burlap_hood", 2, 1, 1]],
	# островки: то, чего на большом острове мало
	"islet": [["rifle", 6, 1, 1], ["ammo_rifle", 12, 8, 16], ["gasoline", 8, 2, 4], ["att_holo", 6, 1, 1], ["att_silencer", 5, 1, 1], ["lamp_oil", 14, 4, 8],
		["gears", 10, 2, 3], ["pipe", 10, 2, 3], ["spring", 8, 2, 3], ["medkit", 10, 1, 2], ["armor", 5, 1, 1], ["gunpowder", 8, 20, 40]],
	"fish": [["raw_fish", 70, 1, 1], ["raw_fish", 12, 2, 2], ["scrap", 8, 2, 6], ["rope", 4, 1, 1], ["cloth", 4, 3, 8], ["watch", 1, 1, 1], ["ammo_pistol", 1, 2, 5]],
	"fish_deep": [["raw_fish", 60, 1, 1], ["raw_fish", 22, 2, 3], ["scrap", 8, 4, 10], ["rope", 3, 1, 1], ["watch", 3, 1, 1], ["gears", 2, 1, 1], ["spring", 2, 1, 1]],
}

const SHOPS := {
	"weapons": {"title": "Оружейник", "greet": "Железо не врёт, друг. Компоненты есть?",
		"stock": [["club", 1], ["machete", 1], ["sword", 1], ["bow", 1], ["arrow", 10], ["pistol", 1], ["shotgun", 1], ["rifle", 1], ["ammo_pistol", 10], ["ammo_shell", 6], ["ammo_rifle", 5], ["armor", 1],
			["metal_frag", 25], ["pipe", 1], ["spring", 1], ["gasoline", 1], ["gunpowder", 10], ["hatchet", 1], ["pickaxe", 1],
			["flashlight", 1], ["att_flashlight", 1], ["att_laser", 1], ["att_holo", 1], ["att_extmag", 1]]},
	"medic": {"title": "Знахарка", "greet": "Опять ранен? Садись, подлатаем.",
		"stock": [["bandage", 1], ["medkit", 1], ["water", 1], ["cloth", 20]]},
	"farmer": {"title": "Фермер", "greet": "Земля кормит тех, кто о ней заботится. Семян?",
		"stock": [["seed_potato", 5], ["seed_corn", 5], ["seed_pumpkin", 3], ["seed_berry", 5], ["seed_cotton", 5], ["seed_flax", 5], ["seed_herbs", 5],
			["manure", 5], ["bucket", 1], ["planter", 1], ["potato", 5], ["corn", 5], ["pumpkin", 1], ["baked_potato", 1], ["berry_mors", 1]]},
	"food": {"title": "Рыбак", "greet": "Свежий улов! Ну... почти свежий.",
		"stock": [["fish", 1], ["cooked_meat", 1], ["fishing_rod", 1], ["canned", 1], ["coconut", 1], ["water", 1], ["rope", 1], ["wood", 100], ["stones", 100]]},
}

static func _roll_table(table: Array) -> Array:
	var total := 0
	for e in table:
		total += int(e[1])
	var r := randf() * total
	for e in table:
		r -= float(e[1])
		if r <= 0.0:
			return [e[0], randi_range(int(e[2]), int(e[3]))]
	return [table[0][0], int(table[0][2])]

static func roll_loot(kind: String) -> Dictionary:
	var items := {}
	var add := func(pair: Array) -> void:
		items[pair[0]] = int(items.get(pair[0], 0)) + int(pair[1])
	match kind:
		# ценность по типу контейнера: бочка < ящик < сундук < военный ящик
		"barrel":
			add.call(["scrap", randi_range(1, 4)])
			if randf() < 0.5:
				add.call(_roll_table(TABLES["junk"]))
		"wood":
			add.call(["scrap", randi_range(3, 9)])
			for i in randi_range(1, 2):
				add.call(_roll_table(TABLES["common"]))
		"chest":
			add.call(["scrap", randi_range(8, 16)])
			for i in randi_range(2, 3):
				add.call(_roll_table(TABLES["common"]))
			if randf() < 0.35:
				add.call(_roll_table(TABLES["rare"]))
			if randf() < 0.05:
				add.call(["keycard_green", 1])
		"military":
			add.call(["scrap", randi_range(14, 28)])
			add.call(_roll_table(TABLES["rare"]))
			if randf() < 0.7:
				add.call(_roll_table(TABLES["rare"]))
			add.call(_roll_table(TABLES["common"]))
			if randf() < 0.12:
				add.call(["keycard_green", 1])
		# островки (0.20): добраться можно только на лодке — и добыча того стоит
		"islet":
			add.call(["scrap", randi_range(25, 45)])
			for i in 2:
				add.call(_roll_table(TABLES["rare"]))
			add.call(_roll_table(TABLES["islet"]))
			if randf() < 0.6:
				add.call(_roll_table(TABLES["islet"]))
			if randf() < 0.2:
				add.call(["keycard_blue", 1])
		# кейсы с ключ-картами: карта следующего уровня наверняка
		"card_green":
			add.call(["scrap", randi_range(6, 12)])
			add.call(["keycard_green", 1])
			add.call(_roll_table(TABLES["common"]))
		"card_blue":
			add.call(["scrap", randi_range(10, 20)])
			add.call(["keycard_blue", 1])
			add.call(_roll_table(TABLES["rare"]))
		"card_red":
			add.call(["scrap", randi_range(15, 25)])
			add.call(["keycard_red", 1])
			add.call(_roll_table(TABLES["rare"]))
		# запертые ящики (взлом, казна, оружейная): лучшая добыча острова
		"elite":
			add.call(["scrap", randi_range(40, 70)])
			add.call([["rifle", "shotgun", "armor", "helmet", "pistol"][randi() % 5], 1])
			add.call([["ammo_rifle", "ammo_shell", "ammo_pistol"][randi() % 3], randi_range(10, 20)])
			add.call(["medkit", randi_range(1, 2)])
			if randf() < 0.6:
				add.call([ATTACH.keys()[randi() % ATTACH.size()], 1])
			for i in 2:
				add.call(_roll_table(TABLES["rare"]))
		# сброшенный с самолёта груз: оружие или броня, патроны, медицина, модуль и компоненты
		"airdrop":
			add.call(["scrap", randi_range(50, 90)])
			add.call([["rifle", "shotgun", "armor", "helmet", "pistol", "rifle"][randi() % 6], 1])
			add.call([["ammo_rifle", "ammo_shell", "ammo_pistol"][randi() % 3], randi_range(15, 30)])
			add.call(["medkit", randi_range(2, 3)])
			add.call([ATTACH.keys()[randi() % ATTACH.size()], 1])
			add.call(["canned", randi_range(2, 4)])
			add.call(["water", randi_range(2, 3)])
			for i in 2:
				add.call(_roll_table(TABLES["rare"]))
			if randf() < 0.25:
				add.call([["keycard_green", "keycard_blue"][randi() % 2], 1])
		"boss":
			add.call(["scrap", randi_range(40, 70)])
			add.call(["sword", 1])
			add.call(["watch", randi_range(1, 2)])
			add.call(_roll_table(TABLES["rare"]))
			add.call(_roll_table(TABLES["bandit"]))
		"bandit":
			add.call(["scrap", randi_range(2, 10)])
			if randf() < 0.8:
				add.call(_roll_table(TABLES["bandit"]))
		"zombie":
			if randf() < 0.35:
				add.call(["scrap", randi_range(1, 3)])
			if randf() < 0.015:
				add.call(["keycard_green", 1])
		"fish":
			add.call(_roll_table(TABLES["fish"]))
		"fish_deep":
			add.call(_roll_table(TABLES["fish_deep"]))
		"wreck":
			items = {"scrap": 5, "club": 1, "bandage": 2, "water": 1, "canned": 1, "cloth": 10, "wood": 40}
	return items

## Порядок ценности контейнеров (для тестов и подсказок)
const CONTAINER_TIERS := ["barrel", "wood", "chest", "military"]

static func price_of(id: String, count: int = 1) -> int:
	return maxi(1, roundi(float(ITEMS[id]["price"]) * count))

## Торговцы скупают вещи за четверть цены. Дешёвое (ресурсы, патроны) принимают только партиями,
## чтобы партия стоила хотя бы 1 компонент — раньше 1 дерево за 0,1 продавалось за целый компонент.
const SELL_RATE := 0.25

static func sell_price_of(id: String, count: int = 1) -> int:
	return floori(float(ITEMS[id]["price"]) * count * SELL_RATE + 0.0001)

## Сколько штук нужно сдать за раз
static func sell_lot(id: String) -> int:
	var u := float(ITEMS[id]["price"]) * SELL_RATE
	if u >= 1.0:
		return 1
	var n := maxi(1, ceili(1.0 / u - 0.0001))
	while sell_price_of(id, n) < 1:
		n += 1
	return n

static func stack_of(id: String) -> int:
	return int(ITEMS.get(id, {}).get("stack", 1))

static func is_weapon(id: String) -> bool:
	return WEAPONS.has(id) and id != "fists"

static func item_name(id: String) -> String:
	return String(ITEMS[id]["name"]) if ITEMS.has(id) else id
