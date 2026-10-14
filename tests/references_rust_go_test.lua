local check = require("occurrence_samples").check
local tests = {}

tests["rust: local variables, shadowing and patterns"] = function()
  check("rust", [[
    fn add(«total»: i32) -> i32 {
        let total = ‹total› + 1;
        total
    }
    fn other() -> i32 { total }
  ]], [[
    fn add(total: i32) -> i32 {
        let mut «total» = total + 1;
        «total» += 1;
        println!("{}", ‹total›);
        ‹total›
    }
  ]], [[
    fn show(total: Option<i32>) {
        if let Some(«total») = total { print(‹total›) } else { print(total) }
    }
  ]], [[
    fn show(shape: Shape) -> i32 {
        match shape {
            Shape::Circle(«total») if ‹total› > 1 => ‹total›,
            Shape::Square { total } => total,
            total => total,
        }
    }
  ]], [[
    fn show(rows: Vec<i32>) {
        for (index, «total») in rows.iter() { print(‹total›) }
        rows.map(|total| total + 1);
        let Some(total) = rows else { return };
    }
  ]], [[
    const «MAX»: i32 = 1;
    fn show(value: i32) { match value { ‹MAX› => 1, _ => 2 } }
  ]])
end

tests["rust: fields, methods and paths are members"] = function()
  check("rust", [[
    struct Invoice { ‹total›: i32 }
    impl Invoice {
        fn new(total: i32) -> Self { Self { total } }
        fn load() -> Self { Self { «total»: 1 } }
        fn add(&mut self) {
            self.«total» += 1;
            println!("{} {}", self.kind.name, self.‹total›);
        }
    }
  ]], [[
    impl Invoice {
        fn ‹new›() -> Self { new() }
        fn load() -> Self { Self::‹new›() }
    }
    fn show() { Invoice::‹new›() }
  ]], [[
    enum Shape { ‹Circle›(f64), Dot }
    fn show(shape: Shape) { match shape { Shape::‹Circle›(r) => r, _ => 0.0 } }
  ]])
end

tests["rust: types, imports and generics"] = function()
  check("rust", [[
    use std::collections::{HashMap, ‹HashSet›};
    fn load() -> ‹HashSet›<i32> { ‹HashSet›::new() }
  ]], [[
    use std::fmt::{self as total, ‹Display›};
    impl ‹Display› for Invoice {}
  ]], [[
    fn first<‹T›: Clone>(value: ‹T›) -> ‹T› { value }
    fn second<T>(value: T) -> T { value }
  ]])
end

tests["rust: keywords, literals and comments are not names"] = function()
  check("rust", [[
    ×pub ×fn add(×&×self, value: ×i32) -> ×Self { ×let ×_ = ×self.value×; ×"va×lue" } ×// value
    ×const MAX: i32 ×= ×1;
  ]])
end

tests["go: short declarations in statements"] = function()
  check("go", [[
    package main

    func show(«err» error) {
        if err := load(‹err›); err != nil {
            print(err)
        }
        print(‹err›)
    }
  ]], [[
    package main

    func show(err error) {
        if «err» := load(err); ‹err› != nil {
            print(‹err›)
        } else {
            print(‹err›)
        }
        print(err)
    }
  ]], [[
    package main

    func show(total int) {
        for «total» := 0; ‹total› < 3; «total»++ {
            total := ‹total›
            print(total)
        }
    }
  ]], [[
    package main

    func show(«rows» []int) {
        for _, rows := range ‹rows› {
            print(rows)
        }
        switch rows := ‹rows›; rows {
        case 1:
            print(rows)
        }
    }
  ]])
end

tests["go: named results and type switches"] = function()
  check("go", [[
    package main

    func load() (rows []int, «err» error) {
        rows, «err» := read()
        «err» = nil
        return rows, ‹err›
    }
  ]], [[
    package main

    func show(value any) {
        switch «total» := value.(type) {
        case int:
            print(‹total›)
        }
        select {
        case total := <-ready:
            print(total)
        }
    }
  ]])
end

tests["go: package names, fields and methods"] = function()
  check("go", [[
    package main

    func show() { print(‹total›) }

    var «total» = 1

    func other(total int) { print(total) }
  ]], [[
    package main

    type Invoice struct{ ‹Total› int }

    func (invoice *Invoice) Add(Total int) {
        invoice.«Total» += Total
        load(Invoice{«Total»: Total})
    }
  ]], [[
    package main

    func show(«total» string) {
        load(map[string]int{‹total›: 1}, Invoice{total: 2})
    }
  ]], [[
    package main

    func First[‹T› any](value ‹T›) ‹T› { return value }
    func Second[T any](value T) T { return value }
  ]])
end

tests["go: keywords, literals and comments are not names"] = function()
  check("go", [[
    ×package main

    ×func show(value int) ×{
        ×_ ×= ×"va×lue"
        ×return ×nil ×// value
    }
  ]])
end

return tests
