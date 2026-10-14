local samples = require("navigation_samples")
local tests = {}

tests["Go: packages, aliases and the own package"] = function()
  samples.check({
    ["go.mod"] = "module example.com/shop\n\ngo 1.24",
    ["models/invoice.go"] = [[
      package models

      const «Limit» = 3

      type «Invoice» struct{}

      func «Load»() Invoice { return Invoice{} }
    ]],
    ["cmd/main.go"] = [[
      package main

      import (
        "fmt"

        stored "example.com/shop/models"
      )

      func main() {
        «made» := stored.‹Load›()
        var other stored.‹Invoice›
        fmt.‹Println:nothing›(‹made›, other, stored.‹Limit›)
        ‹helper›()
      }
    ]],
    ["cmd/helper.go"] = [[
      package main

      func «helper»() {}
    ]],
    ["zoo/zoo.go"] = [[
      package zoo

      const Limit = 1

      func Load() {}
      func helper() {}
    ]],
  })
end

tests["Go: fields and methods of the type of the receiver"] = function()
  samples.check({
    ["go.mod"] = "module example.com/shop",
    ["models/models.go"] = [[
      package models

      type «Meta» struct {
        «Name» string
      }

      type Line struct {
        «Total:Line.Total» int
      }

      type Invoice struct {
        Meta
        «Total:Invoice.Total» int
        «Lines» []Line
      }

      func (invoice *Invoice) «Pay:Invoice.Pay»() { invoice.‹Total:Invoice.Total›++ }

      func (line Line) «Pay:Line.Pay»() {}
    ]],
    ["cmd/main.go"] = [[
      package main

      import "example.com/shop/models"

      func run(invoice *models.Invoice) {
        invoice.‹Pay:Invoice.Pay›()
        invoice.‹Name›
        invoice.‹Lines›[0].‹Pay:Line.Pay›()
        for _, line := range invoice.Lines {
          line.‹Total:Line.Total›++
        }
        made := models.Invoice{‹Total:Invoice.Total›: 1, ‹Meta›: models.Meta{}}
        made.‹Pay:Invoice.Pay›()
      }
    ]],
  })
end

tests["Rust: crates, modules and used names"] = function()
  samples.check({
    ["Cargo.toml"] = [[
      [workspace]
      members = ["crates/models"]

      [package]
      name = "shop"
    ]],
    ["crates/models/Cargo.toml"] = [[
      [package]
      name = "shop-models"
    ]],
    ["crates/models/src/lib.rs"] = [[
      pub struct «Order»;
    ]],
    ["src/main.rs"] = [[
      mod pay;
      use crate::pay::{‹Invoice›, load as read};
      use shop_models::‹Order›;
      use std::collections::‹HashMap:nothing›;

      fn main() {
          let «made»: ‹Invoice› = ‹read:load›();
          ‹Order›;
          ‹made›;
          pay::‹load›();
      }
    ]],
    ["src/pay.rs"] = [[
      pub struct «Invoice»;
      pub fn «load»() -> Invoice { Invoice }
    ]],
    ["zoo/src/pay.rs"] = [[
      pub struct Invoice;
      pub fn load() {}
      pub struct Order;
    ]],
  })
end

tests["Rust: members, variants and traits"] = function()
  samples.check({
    ["Cargo.toml"] = "[package]\nname = \"shop\"",
    ["src/models.rs"] = [[
      pub enum State { «Paid», Open }
      pub trait Saved { fn «save»(&self) {} }
      pub struct Line { pub «total:Line.total»: u32 }
      pub struct Invoice { pub «total:Invoice.total»: u32, pub lines: Vec<Line> }
      impl Saved for Invoice {}
      impl Invoice {
          pub fn «new:Invoice.new»() -> Self { todo!() }
          pub fn «pay»(&self) -> u32 { self.‹total:Invoice.total› }
      }
      impl Line {
          pub fn new() -> Self { todo!() }
      }
    ]],
    ["src/main.rs"] = [[
      use crate::models::{Invoice, State};

      fn run(invoice: &Invoice, state: State) {
          invoice.‹pay›();
          invoice.‹save›();
          let made = Invoice::‹new:Invoice.new›();
          made.‹total:Invoice.total›;
          for line in invoice.lines.iter() { line.‹total:Line.total›; }
          State::‹Paid›;
      }
    ]],
  })
end

return tests
