local check = require("occurrence_samples").check
local tests = {}

tests["a parameter and the local variable that shadows it"] = function()
  check("swift", [[
    func add(«total»: Int) -> Int {
      let total = ‹total› + 1
      return total
    }
  ]], [[
    func add(total: Int) -> Int {
      let «total» = total + 1
      print("sum \(‹total›) total")
      return ‹total›
    }
    func other() { print(total) }
  ]], [[
    func add(of total: Int, by step: Int = 1) {
      items.map { «total» in ‹total› }
    }
  ]])
end

tests["a bare name of the own member is the member"] = function()
  check("swift", [[
    struct Invoice {
      var «total»: Int = 0
      var double: Int { ‹total› * 2 }
      init(total: Int) { self.«total» = total }
      mutating func add(value: Int) {
        «total» += value
        let total = self.‹total›
        print(total)
      }
    }
    extension Invoice {
      func show() { print(‹total›) }
    }
    let invoice = Invoice(‹total›: 3)
    invoice.‹total›
  ]], [[
    class Base { var «total» = 1 }
    class Invoice: Base { func show() { print(‹total›) } }
    func show() { print(total) }
  ]], [[
    protocol Priced { var ‹total›: Int { get } }
    struct Other { func ‹total›() {} }
  ]], [[
    enum Shape {
      case ‹circle›(radius: Int), square
      func isRound() -> Bool { self == .‹circle›(radius: 1) }
    }
    let shape = Shape.‹circle›(radius: 2)
    let circle = 1
  ]])
end

tests["a wrapped property keeps its name behind the dollar sign"] = function()
  check("swift", [[
    struct Screen: View {
      @State private var «name» = "a"
      var body: some View { TextField(‹name›, text: ‹$name›) }
    }
  ]])
end

tests["argument labels are not the variable"] = function()
  check("swift", [[
    func show(«total»: Int) {
      show(total: ‹total›)
    }
  ]], [[
    func show(‹total› value: Int, total: Int) {
      show(‹total›: 1, other: 2)
    }
  ]])
end

tests["bindings in conditions"] = function()
  check("swift", [[
    func show(total: Int?) {
      if let «total» = total, ‹total› > 1 {
        print(‹total›)
      } else {
        print(total)
      }
    }
  ]], [[
    func show(«total»: Int?) {
      print(‹total›)
      guard let total = ‹total› else { return }
      print(total)
    }
  ]], [[
    func show(total: Int?) {
      print(total)
      guard let «total» = total, ‹total› > 1 else { return }
      print(‹total›)
    }
  ]], [[
    func show(total: Int?) {
      if let first = total, let «total» = total, let next = ‹total› { print(‹total›) }
    }
  ]], [[
    func show(total: Int?) {
      if let «total» { print(‹total›) }
      while let total = next() { print(total) }
    }
  ]], [[
    func show(shape: Shape) {
      if case let .circle(«total») = shape { print(‹total›) }
      print(total)
    }
  ]], [[
    func show(shape: Shape) {
      switch shape {
      case .circle(let «total») where ‹total› > 1: print(‹total›)
      case let .square(total): print(total)
      case .dot: print(total)
      }
    }
  ]])
end

tests["loops, closures, errors and tuples"] = function()
  check("swift", [[
    func show(«total»: [Int]) {
      for total in ‹total› { print(total) }
    }
  ]], [[
    func show(total: [Int]) {
      for (index, «total») in total.enumerated() where ‹total› > index { print(‹total›) }
    }
  ]], [[
    items.map { ‹$0›.name + ‹$0›.kind }
    items.map { $0.name }
  ]], [[
    func show() {
      do { let error = 1 } catch { print(‹error›) }
      do { try load() } catch let error { print(error) }
    }
  ]], [[
    func show() {
      let (first, «total») = pair
      let sum = (total: ‹total›, 1)
      Task { [copy = ‹total›] in print(copy, ‹total›) }
    }
  ]])
end

tests["types and their parameters"] = function()
  check("swift", [[
    struct ‹Invoice›: Codable {
      static let shared = ‹Invoice›()
    }
    extension ‹Invoice› {}
    func load() -> [‹Invoice›] { [] }
  ]], [[
    struct Box<‹Item›: Codable> where ‹Item›: Equatable { let item: ‹Item› }
    struct Other<Item> { let item: Item }
    extension Box { func load() -> ‹Item› {} }
  ]])
end

tests["keywords, literals and comments are not names"] = function()
  check("swift", [[
    ×func add(×_ value: Int) ×-> Int { ×return ×self×.value ×+ ×1 } ×// va×lue
    ×var name ×= ×"va×lue"
    ×let done = ×true
    ×init() { ×defer { ×super×.show() } }
  ]])
end

return tests
