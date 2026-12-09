extends Node2D
# MOR: Time Shard — three-room time puzzle. Fixed 60 Hz simulation.
const MAX_CHARGE = 540
const BW = 22.0
const BH = 34.0
const FY = 434.0
const NAMES = ["Галерея розлому", "Зала механізму", "Зала відлуння"]
const HINTS = ["Забери уламок праворуч. Міст зникне — R поверне тебе до виходу.", "На золотому якорі R відмотує лише платформу. Поверни її й застрибни.", "Стань на плиту ліворуч на 4 с. Відмотайся до початку й пройди ворота."]
var room: int = 0
var p: Dictionary = {}
var t: int = 0
var charge: int = MAX_CHARGE
var shard: bool = false
var history: Array[Dictionary] = []
var discarded: Array[Dictionary] = []
var echo_path: Array[Dictionary] = []
var echo_pos: Dictionary = {}
var echo_i: int = 0
var mode: String = "play"
var latch: bool = false
var was_r: bool = false
var rew: bool = false
var notice: String = ""
var font: Font = ThemeDB.fallback_font
var testing: bool = false

func reset(n: int = 0) -> void:
	room = n
	p = {"x": 440.0 if n == 2 else 48.0, "y": FY-BH, "v": 0.0, "ground": true, "ride": false}
	t = 300 if n == 1 else 0
	charge = MAX_CHARGE
	shard = false
	history.clear()
	discarded.clear()
	echo_path.clear()
	echo_pos.clear()
	echo_i = 0
	mode = "play"
	latch = false
	was_r = false
	rew = false
	notice = ""

func _ready() -> void:
	Engine.physics_ticks_per_second = 60
	reset()
	testing = "--self-test" in OS.get_cmdline_user_args()
	if testing:
		call_deferred("self_test")

func platform_x() -> float:
	return 210.0 + 445.0 * clampf(float(t), 0.0, 300.0) / 300.0

func floors() -> Array[Rect2]:
	var result: Array[Rect2] = []
	if room == 0:
		result = [Rect2(0,FY,220,106), Rect2(665,FY,295,106)]
		if not shard:
			result.append(Rect2(292,FY,106,22))
			result.append(Rect2(480,FY,106,22))
	elif room == 1:
		result = [Rect2(0,FY,210,106), Rect2(740,FY,220,106), Rect2(platform_x(),420,130,16)]
	else:
		result = [Rect2(0,FY,960,106)]
	return result

func body_rect() -> Rect2:
	return Rect2(p.x,p.y,BW,BH)

func on_plate(q: Dictionary) -> bool:
	return not q.is_empty() and q.x+BW>70 and q.x<125 and q.y+BH>=FY-3 and q.y+BH<=FY+3

func gate_open() -> bool:
	return room == 2 and (on_plate(p) or on_plate(echo_pos))

func simulate(direction: int, jump: bool, r: bool) -> void:
	rew = false
	if mode == "win" or mode == "lost":
		return
	if r and charge > 0:
		if room == 1 and p.ground and p.x < 190 and p.y+BH == FY and mode == "play":
			if t > 0:
				t = maxi(0,t-2)
				charge -= 1
			rew = true
			was_r = true
			latch = jump
			return
		if not history.is_empty():
			if not was_r:
				discarded.clear()
				echo_path.clear()
				echo_pos.clear()
			discarded.append(p.duplicate())
			var state: Dictionary = history.pop_back()
			p = state.p.duplicate()
			t = state.t
			charge -= 1
			mode = "play"
			rew = true
			was_r = true
			latch = jump
			return
		if mode == "play":
			return
	if was_r:
		if room == 2 and discarded.size() > 1:
			echo_path = discarded.duplicate(true)
			echo_path.reverse()
			echo_i = 0
			echo_pos = {}
		discarded.clear()
		was_r = false
	if mode == "hurt":
		if charge == 0 or history.is_empty():
			mode = "lost"
		return
	history.append({"p":p.duplicate(),"t":t})
	if history.size() > MAX_CHARGE:
		history.pop_front()
	var prev: float = platform_x()
	t += 1
	if echo_i < echo_path.size():
		echo_pos = echo_path[echo_i]
		echo_i += 1
	else:
		echo_pos = {}
	if room == 1 and p.ride:
		p.x += platform_x()-prev
	if jump and not latch and p.ground:
		p.v = -500.0
		p.ground = false
		p.ride = false
	latch = jump
	var x: float = clampf(p.x+direction*250.0/60.0,0,960-BW)
	if room == 2 and not gate_open() and x+BW>725 and x<751:
		x = 725-BW if p.x<725 else 751.0
	p.x = x
	var old: float = p.y+BH
	p.v += 1050.0/60.0
	p.y += p.v/60.0
	p.ground = false
	p.ride = false
	for f in floors():
		if p.v>=0 and old<=f.position.y+0.01 and p.y+BH>=f.position.y and p.x+BW>f.position.x and p.x<f.end.x:
			p.y = f.position.y-BH
			p.v = 0.0
			p.ground = true
			p.ride = room==1 and f.position.y==420
			break
	if room == 0 and not shard and body_rect().intersects(Rect2(834,394,32,40)):
		shard = true
		notice = "Уламок поза часом. Повернись через минуле!"
	if p.y>570:
		mode = "hurt" if charge>0 and not history.is_empty() else "lost"
		return
	var exit_rect: Rect2 = Rect2(24 if room==0 else 885,360,45,74)
	if body_rect().intersects(exit_rect) and (room!=0 or shard):
		if room == 2:
			mode = "win"
		else:
			reset(room+1)

func _physics_process(_delta: float) -> void:
	if testing:
		return
	var left: bool = Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right: bool = Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var jump: bool = Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W)
	simulate(int(right)-int(left),jump,Input.is_physical_key_pressed(KEY_R))
	queue_redraw()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ENTER:
		reset(0 if mode=="win" else room)

func label_at(text: String, x: float, y: float, size: int = 14, color: Color = Color("e2d8c5")) -> void:
	draw_string(font,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func arch(x: float,y: float,w: float,h: float,color: Color,weight: float) -> void:
	var points = PackedVector2Array([Vector2(x,y+h),Vector2(x,y+h*0.32)])
	for i in range(21):
		var u: float = float(i)/20.0
		points.append(Vector2(x+w*u,y+h*0.32*absf(2.0*u-1.0)**1.6))
	points.append(Vector2(x+w,y+h))
	draw_polyline(points,color,weight,true)

func stone(f: Rect2) -> void:
	draw_rect(f,Color("24262b"))
	draw_rect(Rect2(f.position,Vector2(f.size.x,4)),Color("92806a"))
	for y in range(int(f.position.y)+12,int(f.end.y),19):
		draw_line(Vector2(f.position.x,y),Vector2(f.end.x,y),Color("10151c"))
		for x in range(int(f.position.x)+14,int(f.end.x),36):
			draw_line(Vector2(x,y),Vector2(x,minf(y+19,f.end.y)),Color("141820"))

func person(q: Dictionary, color: Color) -> void:
	if q.is_empty():
		return
	var at: Vector2 = Vector2(q.x,q.y)
	draw_rect(Rect2(at+Vector2(6,1),Vector2(11,11)),Color(Color("d8c4a2"),color.a))
	draw_rect(Rect2(at+Vector2(5,5),Vector2(13,4)),Color(Color("383540"),color.a))
	draw_colored_polygon(PackedVector2Array([at+Vector2(5,12),at+Vector2(17,12),at+Vector2(25,32),at+Vector2(-5,32)]),color)
	draw_rect(Rect2(at+Vector2(5,30),Vector2(5,4)),Color(Color("bca88a"),color.a))
	draw_rect(Rect2(at+Vector2(14,30),Vector2(5,4)),Color(Color("bca88a"),color.a))

func _draw() -> void:
	if p.is_empty():
		return
	draw_rect(Rect2(0,0,960,540),Color("1b222b"))
	for i in range(-1,6):
		var x: float = i*202+30
		arch(x,125,165,310,Color("34363b"),13)
		arch(x+17,145,131,290,Color("171d26"),4)
		draw_rect(Rect2(x-10,214,20,220),Color("25292f"))
	for i in range(7):
		var x: float = i*151+43
		draw_line(Vector2(x,110),Vector2(x,215+(i%3)*24),Color("524a43"),2)
	for i in range(80):
		draw_rect(Rect2((i*197+37)%960,115+(i*73)%390,1,2),Color("bbb09b28"))
	draw_rect(Rect2(0,434,960,106),Color("090c13"))
	if room == 0 and shard:
		for x in [292,480]:
			draw_rect(Rect2(x,434,106,22),Color("667a7c"),false,1)
	if room == 1:
		draw_line(Vector2(210,428),Vector2(785,428),Color("5b5147"),3)
	for f in floors():
		stone(f)
	if room == 0 and not shard:
		draw_colored_polygon(PackedVector2Array([Vector2(850,395),Vector2(864,409),Vector2(850,423),Vector2(836,409)]),Color("a7e5cb"))
		label_at("УЛАМОК",820,376,12,Color("b6e2ce"))
	if room == 1:
		draw_rect(Rect2(30,428,155,6),Color("c1a66f"))
		label_at("ЧАСОВИЙ ЯКІР",50,382,12,Color("e3c891"))
	if room == 2:
		draw_rect(Rect2(70,428,55,6),Color("b7edc1") if gate_open() else Color("b09a66"))
		label_at("НАТИСКНА ПЛИТА",45,382,11,Color("dbc38d"))
		if not gate_open():
			draw_rect(Rect2(725,132,26,302),Color("24272f"))
			for x in range(728,751,7):
				draw_rect(Rect2(x,132,3,302),Color("9a8970"))
		else:
			draw_rect(Rect2(725,115,26,23),Color("8e8069"))
		label_at("ВІДКРИТО" if gate_open() else "ВОРОТА",709,157,11)
		person(echo_pos,Color(0.4,0.83,0.82,0.55))
	var px: float = 24.0 if room==0 else 885.0
	var opened: bool = room!=0 or shard
	arch(px,348,45,86,Color("51483e"),12)
	arch(px,348,45,86,Color("8cd9bf") if opened else Color("71656b"),3)
	draw_rect(Rect2(px+5,380,35,54),Color("4c8b7866") if opened else Color("36303b"))
	label_at("ВИХІД" if opened else "ЗАМКНЕНО",px-5,337,11)
	if mode == "play" or mode == "win":
		person(p,Color("8fd5d1") if rew else Color("8b6c67"))
	draw_rect(Rect2(0,0,960,103),Color("0e151f"))
	label_at("0%d / 03" % (room+1),23,23,12,Color("c9ab77"))
	label_at(NAMES[room],23,48,23,Color("e9d7b4"))
	label_at("РЕЗЕРВ ЧАСУ",716,20,12,Color("c7b48c"))
	draw_rect(Rect2(716,30,220,9),Color("3c4148"))
	draw_rect(Rect2(716,30,220.0*charge/MAX_CHARGE,9),Color("79c4b6"))
	label_at("%.1f с / 9.0 с" % (charge/60.0),716,57,12)
	label_at(HINTS[room],23,85,14)
	if not notice.is_empty():
		label_at(notice,300,125,14,Color("c8ecd5"))
	if rew:
		draw_rect(Rect2(2,2,956,536),Color("76d8ca"),false,3)
		label_at("ПЕРЕМОТКА",430,152,15,Color("b2e7df"))
	if mode != "play":
		draw_rect(Rect2(0,103,960,437),Color("080b14b9"))
		draw_rect(Rect2(210,205,540,126),Color("171e29"))
		draw_rect(Rect2(210,205,540,126),Color("9a8464"),false,1)
		label_at("ВИХІД З ПІДЗЕМЕЛЛЯ" if mode=="win" else ("ЧАС ЗУПИНИВСЯ" if mode=="hurt" else "ПОРАЗКА"),310,247,26,Color("e1c38f"))
		label_at("Усі зали пройдено. Enter — нова гра." if mode=="win" else ("R — повернутися. Enter — повторити залу." if mode=="hurt" else "Резерв вичерпано. Enter — повторити залу."),280,287,16)
	label_at("A/D або стрілки — рух | Space — стрибок | R — час | Enter — повторити",20,526,12,Color("c7b48c"))

func frames(n: int, d: int = 0, jump: bool = false, r: bool = false) -> void:
	for i in range(n):
		simulate(d,jump,r)

func self_test() -> void:
	reset(0)
	frames(35,1); frames(44,1,true); frames(15); frames(44,1,true); frames(15); frames(45,1,true); frames(15); frames(23,1)
	if not shard:
		push_error("FAIL: shard not collected")
		get_tree().quit(1)
		return
	frames(236,0,false,true); frames(1)
	if room != 1:
		push_error("FAIL: room 1")
		get_tree().quit(1)
		return
	frames(150,0,false,true); frames(31,1); frames(42,1,true); frames(18); frames(280); frames(36,1,true); frames(25,1)
	if room != 2:
		push_error("FAIL: room 2")
		get_tree().quit(1)
		return
	frames(96,-1); frames(240); frames(336,0,false,true); frames(70,1); frames(35)
	if not gate_open():
		push_error("FAIL: echo")
		get_tree().quit(1)
		return
	frames(60,1)
	if mode != "win":
		push_error("FAIL: room 3")
		get_tree().quit(1)
		return
	print("PASS: all three rooms, time anchor and echo")
	get_tree().quit(0)
