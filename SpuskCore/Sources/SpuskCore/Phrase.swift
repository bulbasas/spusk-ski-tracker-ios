/// What the voice says after a run. `record`: it was the fastest run of the season.
public func runPhrase(_ run: RunStats, withTurns: Bool, record: Bool = false) -> String {
    let avg = Int((run.avgSpeed * 3.6).rounded())
    let max = Int((run.maxSpeed * 3.6).rounded())
    let km = plural(max, "километр", "километра", "километров")
    let turns = withTurns ? " \(run.turns) \(plural(run.turns, "поворот", "поворота", "поворотов"))." : ""
    return "Спуск \(run.number). Средняя скорость \(avg), максимальная \(max) \(km) в час.\(turns)\(record ? " Рекорд сезона." : "")"
}
