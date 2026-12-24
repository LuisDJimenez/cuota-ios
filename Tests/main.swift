import Foundation

// Runs on the build machine before the app is built: dates, charges and paid rules.
func check(_ ok: Bool, _ what: String) { if !ok { print("FAILED: \(what)"); exit(1) } }

check(Day(1970, 1, 1).n == 0, "epoch")
check(Day(iso: "2026-12-24")?.iso == "2026-12-24", "round trip")
check(Day(2026, 12, 24).weekday == 3, "Thursday")
for i in -40000...40000 { let p = Day(n: i).parts; check(Day(p.y, p.m, p.d).n == i, "day \(i)") }

func sub(_ date: String, _ unit: String = "month", _ n: Int = 1) -> Sub { var s = Sub(); s.name = "x"; s.date = date; s.unit = unit; s.n = n; s.price = 10; return s }
let jan31 = sub("2026-01-31")
check(jan31.charge(1).iso == "2026-02-28" && jan31.charge(2).iso == "2026-03-31", "month ends")
check(sub("2024-02-29", "year").charge(1).iso == "2025-02-28", "leap year")
check(jan31.charges(from: Day(2035, 6, 1), to: Day(2035, 6, 30)).map(\.iso) == ["2035-06-30"], "far ahead")
check(sub("2026-12-24", "week").charges(from: Day(2026, 12, 1), to: Day(2026, 12, 31)).map(\.iso) == ["2026-12-24", "2026-12-31"], "weekly")
check(sub("2026-01-15", "month", 3).charges(from: Day(2026, 1, 1), to: Day(2026, 12, 31)).count == 4, "quarterly")
check(sub("2026-12-21", "year").next(after: Day(2026, 12, 24))?.iso == "2027-12-21", "next yearly")

var s = sub("2026-12-01")
s.since = "2026-12-01"
let today = Day(2026, 12, 24), first = Day(2026, 12, 1)
check(s.isPaid(first, today: today), "automatic")
s.auto = false
check(!s.isPaid(first, today: today), "by hand")
s.st["2026-12-01"] = "paid"
check(s.isPaid(first, today: today), "marked")
s.ended = "2027-01-01"
check(s.charges(from: first, to: Day(2027, 6, 1)).count == 1, "cancelled")
check(!sub("2026-12-24").isPaid(today, today: today), "due today")

func mark(_ day: Day, _ paid: Bool...) -> DayMark { DayMark(day, paid.map { Charge(sub: s, day: day, paid: $0) }, today: today) }
check(mark(today) == .free && mark(first, true, true) == .paid, "free and paid days")
check(mark(first, true, false) == .late && mark(today, true, false) == .due, "partly paid days")

let old = #"[{"name":"Spotify Premium","date":"2026-02-22","price":null,"color":3}]"#
let read = try JSONDecoder().decode([Sub].self, from: Data(old.utf8))
check(read[0].icon == "headphones" && read[0].price == nil && read[0].auto, "sparse backup")
print("All checks passed")
