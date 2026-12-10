extends RefCounted
## Where an effect sits in a preview: a box around its origin that holds most of it, and the floor (if it has one).
## Numbers come from M2 measurements at size 1 (the far debris and stray sparks are left outside on purpose).

## {"box": Rect2 (origin at 0,0, y down), "floor": float or NAN}
static func frame(e: Dictionary, style_size: float) -> Dictionary:
	var k: float = style_size * float(e.get("size", 1.0))
	var t: int = int(e.get("strength", 2))
	var tier_k: float = [0.7, 1.0, 1.3][t - 1]
	var box := Rect2()
	var floor_y := NAN
	match str(e.kind):
		"hit":
			box = Rect2(-180, -150, 360, 300)
		"guard":
			box = Rect2(-140, -150, 280, 300)
		"explosion":
			if e.get("airborne", false):
				box = Rect2(-200, -200, 400, 400)
			else:
				# 3D sets give the floor distance in metres (1 recipe px = 0.012 m)
				var g: float = float(e.ground_m) / 0.012 if e.has("ground_m") else float(e.get("ground_px", 62.0)) * k
				box = Rect2(-260 * tier_k * k, -300 * tier_k * k, 520 * tier_k * k, 300 * tier_k * k + g + 24 * k)
				return {"box": box, "floor": g}
		"pickup":
			box = Rect2(-90, -100, 180, 180)
		"land":
			box = Rect2(-180, -90, 360, 110)
			return {"box": _scaled(box, tier_k * k), "floor": 0.0}
		"defeat":
			box = Rect2(-150, -150, 300, 300)
		"charge":
			box = Rect2(-120, -120, 240, 240)
		"muzzle":
			# the flash reaches forward along the shot: turn its box with the direction
			var fwd := Rect2(-50, -70, 250, 140)
			box = _turned(fwd, deg_to_rad(float(e.get("direction_deg", 0.0))))
		"dash":
			var up := Vector2.from_angle(deg_to_rad(float(e.get("direction_deg", 0.0)))).y < -0.7
			box = Rect2(-160, -180, 320, 200) if up else Rect2(-230, -140, 460, 160)
			return {"box": _scaled(box, tier_k * k), "floor": 0.0}
		"heal":
			box = Rect2(-120, -210, 240, 225)
			return {"box": _scaled(box, tier_k * k), "floor": 0.0}
		"levelup", "teleport":
			box = Rect2(-150, -320, 300, 335)
			return {"box": _scaled(box, tier_k * k), "floor": 0.0}
		"slam":
			box = Rect2(-240, -200, 480, 220)
			return {"box": _scaled(box, tier_k * k), "floor": 0.0}
		"slash":
			var r: float = (float(e.radius_m) / 0.012 if e.has("radius_m") else float(e.get("radius_px", 120.0))) * k * 1.15
			var a0 := deg_to_rad(float(e.get("swing_from_deg", -143.0)))
			var a1 := deg_to_rad(float(e.get("swing_to_deg", -3.0)))
			var pts := PackedVector2Array([Vector2.ZERO])
			for i in 13:
				pts.append(Vector2.from_angle(lerpf(a0, a1, i / 12.0)) * r)
			var minp := pts[0]
			var maxp := pts[0]
			for p in pts:
				minp = minp.min(p)
				maxp = maxp.max(p)
			return {"box": Rect2(minp, maxp - minp).grow(24 * k), "floor": NAN}
	return {"box": _scaled(box, tier_k * k), "floor": floor_y}

static func _scaled(r: Rect2, f: float) -> Rect2:
	return Rect2(r.position * f, r.size * f)

## The axis-aligned box around `r` turned by `angle` about the origin.
static func _turned(r: Rect2, angle: float) -> Rect2:
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for pt in pts:
		var q: Vector2 = (pt as Vector2).rotated(angle)
		lo = lo.min(q)
		hi = hi.max(q)
	return Rect2(lo, hi - lo)
