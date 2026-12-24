extends Node
## Registers the English and Turkish UI strings with the TranslationServer.
## Use tr("KEY") in code; Labels whose text is a key are translated automatically.

const STRINGS := {
	"TAP_TO_START": ["Tap to start", "Başlamak için dokun"],
	"TAGLINE": ["From the farm to the shelf!", "Tarladan rafa!"],
	"UPGRADES": ["Upgrades", "Geliştirmeler"],
	"UPGRADES_BTN": ["Upgrades", "Geliştir"],
	"UPGRADE": ["Upgrade", "Geliştir"],
	"SETTINGS": ["Settings", "Ayarlar"],
	"BOOST": ["Boost", "Takviye"],
	"BOOST_TITLE": ["Income Boost", "Gelir Takviyesi"],
	"BOOST_DESC": ["Double income for 60 seconds", "60 saniye boyunca çift kazanç"],
	"BOOST_ACTIVE": ["2x income!", "2x kazanç!"],
	"ACTIVATE": ["Activate", "Etkinleştir"],
	"READY_IN": ["Ready in %s", "%s sonra hazır"],
	"LEVEL_UP": ["LEVEL UP!", "SEVİYE ATLADIN!"],
	"LEVEL_N": ["Level %d", "%d. Seviye"],
	"CONTINUE": ["Continue", "Devam"],
	"COLLECT": ["Collect", "Topla"],
	"WELCOME_BACK": ["Welcome back!", "Tekrar hoş geldin!"],
	"OFFLINE_TEXT": ["Your shop kept selling while you were away", "Sen yokken dükkânın satış yapmaya devam etti"],
	"MAX": ["MAX", "MAKS"],
	"LV": ["Lv %d", "Sv %d"],
	"SOUND": ["Sound", "Ses"],
	"MUSIC": ["Music", "Müzik"],
	"VIBRATION": ["Vibration", "Titreşim"],
	"LANGUAGE": ["Language", "Dil"],
	"LANG_NAME": ["English", "Türkçe"],
	"RESET": ["Reset progress", "İlerlemeyi sıfırla"],
	"RESET_CONFIRM": ["Tap again to confirm", "Onaylamak için tekrar dokun"],
	"ON": ["On", "Açık"],
	"OFF": ["Off", "Kapalı"],
	"CREDITS": ["Font: Baloo 2 (SIL Open Font License)", "Yazı tipi: Baloo 2 (SIL Open Font License)"],
	"HINT_MOVE": ["Drag anywhere to walk", "Yürümek için ekranı sürükle"],
	"HINT_TAP": ["or tap where you want to go", "ya da gideceğin yere dokun"],
	"PICK_HAND": ["Which hand are you playing with?", "Hangi elinle oynuyorsun?"],
	"PICK_HAND_SUB": ["Buttons move under your thumb", "Butonlar başparmağının altına gelir"],
	"HAND": ["Playing hand", "Oynadığın el"],
	"HAND_LEFT": ["Left", "Sol"],
	"HAND_RIGHT": ["Right", "Sağ"],
	"HAND_LEFT_BIG": ["Left hand", "Sol el"],
	"HAND_RIGHT_BIG": ["Right hand", "Sağ el"],
	"CLOSE": ["Close", "Kapat"],
	"BACK_AGAIN": ["Go back again to quit", "Çıkmak için tekrar geri git"],
	"PERCENT": ["+%d%%", "+%%%d"],
	"NO_MONEY": ["Not enough money", "Yeterli paran yok"],
	"FULL": ["Full", "Dolu"],
	"QUEST_DONE": ["Task done!", "Görev tamam!"],
	"QUEST_CLAIM": ["Tap for your reward", "Ödülün için dokun"],
	"UNLOCKED": ["%s is open!", "%s açıldı!"],
	"HIRED": ["%s hired!", "%s işe başladı!"],
	"GIFT_CASH": ["Gift: +%d", "Hediye: +%d"],
	"GIFT_SPEED": ["Speed boost for 30s!", "30 saniye hız takviyesi!"],
	"RUSH_HOUR": ["Rush hour!", "Yoğun saat!"],
	"RUSH_HOUR_SUB": ["Customers are pouring in", "Müşteri akını başladı"],
	"STREAK_GREAT": ["Happy streak!", "Mutlu seri!"],
	"DAILY_GIFT": ["Daily gift", "Günlük hediye"],
	"DAILY_TEXT": ["Come back every day for bigger gifts!", "Her gün gel, hediyeler büyüsün!"],
	"DAY_N": ["Day %d", "%d. gün"],
	"STAT_STREAK": ["Best happy streak", "En uzun mutlu seri"],
	"VIP_ARRIVED": ["A VIP customer arrived!", "VIP müşteri geldi!"],
	"FEATURE_GIFTS": ["Gift crates will now drop from the sky!", "Artık gökten hediye kutuları düşecek!"],
	"FEATURE_VIP": ["VIP customers start visiting!", "VIP müşteriler gelmeye başladı!"],
	"FEATURE_RUSH": ["Rush hours begin!", "Yoğun saatler başladı!"],
	"FEATURE_ORDERS": ["Couriers now bring special orders!", "Artık kuryeler özel sipariş getirecek!"],
	"ORDER": ["Order", "Sipariş"],
	"ORDER_NEW": ["The courier has an order!", "Kurye sipariş getirdi!"],
	"ORDER_DONE": ["Order delivered", "Sipariş teslim edildi"],
	"ORDER_FAST": ["Fast delivery!", "Hızlı teslimat!"],
	"ORDER_LATE": ["The courier could not wait", "Kurye daha fazla bekleyemedi"],
	"ORDER_NONE": ["The courier will be here soon", "Kurye birazdan gelir"],
	"BRANCH_TITLE": ["New branch", "Yeni şube"],
	"BRANCH_PROGRESS": ["Build everything here to open a new branch", "Yeni şube için buradaki her şeyi aç"],
	"BRANCH_READY": ["Your shop is complete. Time for a new branch!", "Dükkânın tamam. Yeni şube zamanı!"],
	"BRANCH_OPEN": ["Open branch", "Şube aç"],
	"BRANCH_CONFIRM": ["You start over in a new place. Your level and permanent bonuses stay.", "Yeni yerde baştan başlarsın. Seviyen ve kalıcı bonusların kalır."],
	"BRANCH_PERK_INCOME": ["Prices x%s", "Fiyatlar x%s"],
	"BRANCH_PERK_BASKET": ["Basket +1", "Sepet +1"],
	"BRANCH_PERK_SPEED": ["Walking speed +%d%%", "Yürüme hızı +%%%d"],
	"BRANCH_WELCOME": ["%s branch", "%s Şubesi"],
	"BRANCH_WELCOME_SUB": ["Branch %d is open!", "%d. şuben açıldı!"],
	"NOT_NOW": ["Not now", "Şimdi değil"],
	"STAT_ORDERS": ["Orders delivered", "Teslim edilen sipariş"],
	"STAT_BRANCHES": ["Branches", "Şube sayısı"],
	"B_NEIGHBORHOOD": ["Neighborhood", "Mahalle"],
	"B_SEASIDE": ["Seaside", "Sahil"],
	"B_HIGHLAND": ["Highland", "Yayla"],
	"B_BAZAAR": ["Bazaar", "Çarşı"],
	"STATS": ["Statistics", "İstatistikler"],
	"STAT_SERVED": ["Customers served", "Hizmet verilen müşteri"],
	"STAT_SOLD": ["Items sold", "Satılan ürün"],
	"STAT_EARNED": ["Total earned", "Toplam kazanç"],

	# Products (title case) and their plural/lower-case forms for sentences.
	"P_TOMATO": ["Tomato", "Domates"],
	"P_EGG": ["Egg", "Yumurta"],
	"P_CORN": ["Corn", "Mısır"],
	"P_MILK": ["Milk", "Süt"],
	"P_POPCORN": ["Popcorn", "Patlamış Mısır"],
	"P_KETCHUP": ["Ketchup", "Ketçap"],
	"P_CHEESE": ["Cheese", "Peynir"],
	"PL_TOMATO": ["tomatoes", "domates"],
	"PL_EGG": ["eggs", "yumurta"],
	"PL_CORN": ["corn", "mısır"],
	"PL_MILK": ["milk bottles", "şişe süt"],
	"PL_POPCORN": ["popcorn", "patlamış mısır"],
	"PL_KETCHUP": ["ketchup bottles", "ketçap"],
	"PL_CHEESE": ["cheese", "peynir"],

	# Things that can be unlocked.
	"N_SHELF": ["%s Shelf", "%s Rafı"],
	"N_BED_TOMATO": ["Tomato Patch", "Domates Bahçesi"],
	"N_BED_CORN": ["Corn Field", "Mısır Tarlası"],
	"N_COOP": ["Chicken Coop", "Tavuk Kümesi"],
	"N_BARN": ["Cow Barn", "İnek Ahırı"],
	"N_MACHINE_POPCORN": ["Popcorn Machine", "Patlamış Mısır Makinesi"],
	"N_MACHINE_KETCHUP": ["Ketchup Maker", "Ketçap Makinesi"],
	"N_MACHINE_CHEESE": ["Cheese Maker", "Peynir Makinesi"],
	"N_CASHIER": ["Cashier", "Kasiyer"],
	"N_STOCKER": ["Stocker", "Reyon Görevlisi"],

	# Upgrades.
	"U_SPEED": ["Running Shoes", "Koşu Ayakkabısı"],
	"U_SPEED_D": ["Move faster", "Daha hızlı koş"],
	"U_CAPACITY": ["Bigger Basket", "Büyük Sepet"],
	"U_CAPACITY_D": ["Carry more items", "Daha çok ürün taşı"],
	"U_FARM": ["Fertilizer", "Gübre"],
	"U_FARM_D": ["Farm produces faster", "Çiftlik daha hızlı üretir"],
	"U_INCOME": ["Premium Quality", "Kaliteli Ürün"],
	"U_INCOME_D": ["Every sale earns more", "Her satış daha çok kazandırır"],
	"U_STAFF": ["Staff Training", "Personel Eğitimi"],
	"U_STAFF_D": ["Staff move faster, carry more", "Çalışanlar hızlanır, çok taşır"],
	"U_MARKETING": ["Advertising", "Reklam"],
	"U_MARKETING_D": ["More customers visit", "Daha çok müşteri gelir"],

	# Quests.
	"Q_T_HARVEST": ["Harvest 4 tomatoes", "Bahçeden 4 domates topla"],
	"Q_T_STOCK": ["Put 4 tomatoes on the shelf", "Rafa 4 domates diz"],
	"Q_T_SERVE": ["Serve a customer at the register", "Kasada bir müşteriye hizmet et"],
	"Q_T_COLLECT": ["Pick up the money at the register", "Kasadaki paraları topla"],
	"Q_T_UNLOCK": ["Open a new tomato patch", "Yeni bir domates bahçesi aç"],
	"Q_SELL": ["Sell %d %s", "%d %s sat"],
	"Q_HARVEST": ["Harvest %d %s", "%d %s topla"],
	"Q_SERVE": ["Serve %d customers", "%d müşteriye hizmet et"],
	"Q_EARN": ["Earn %d coins", "%d para kazan"],
	"Q_UPGRADE": ["Buy an upgrade", "Bir geliştirme satın al"],
	"Q_ORDER": ["Courier orders to deliver: %d", "Kuryeye %d sipariş teslim et"],
	"Q_VIP": ["Serve a VIP customer", "Bir VIP müşteriye hizmet et"],
	"QUEST": ["Task", "Görev"],
}


func _ready() -> void:
	var en := Translation.new()
	en.locale = "en"
	var trk := Translation.new()
	trk.locale = "tr"
	for key in STRINGS:
		en.add_message(key, STRINGS[key][0])
		trk.add_message(key, STRINGS[key][1])
	TranslationServer.add_translation(en)
	TranslationServer.add_translation(trk)


## Display name of a chain step (shelf, producer, machine or staff).
static func step_name(step: Dictionary) -> String:
	match step.get("kind", ""):
		"shelf":
			return TranslationServer.translate("N_SHELF") % TranslationServer.translate("P_" + str(step["product"]).to_upper())
		"producer":
			return TranslationServer.translate("N_" + str(step["type"]).to_upper())
		"machine":
			return TranslationServer.translate("N_MACHINE_" + str(step["product"]).to_upper())
		"staff":
			return TranslationServer.translate("N_" + str(step["role"]).to_upper())
	return ""
