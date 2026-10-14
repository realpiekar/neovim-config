local samples = require("navigation_samples")
local tests = {}

tests["Scala: packages, companions and wildcards"] = function()
  samples.check({
    ["src/main/scala/shop/models/Invoice.scala"] = [[
      package shop.models

      object Invoice {
        def «empty»: Invoice = new Invoice(0)
      }
      case class «Invoice»(«total»: Int) {
        def «pay»(): Int = ‹total›
      }
      object State {
        case object «None:State.None»
      }
    ]],
    ["src/main/scala/shop/models/Order.scala"] = [[
      package shop.models
      class «Order»
    ]],
    ["src/main/scala/shop/Main.scala"] = [[
      package shop

      import shop.models._
      import shop.models.{Invoice => Stored}
      import scala.concurrent.‹Future:nothing›

      class Main(val «stored»: Stored) {
        def run(invoice: ‹Invoice›): Option[Order] = {
          val «paid» = invoice.‹pay›()
          Invoice.‹empty›
          ‹stored›.‹total›
          State.‹None:State.None›
          new ‹Order›()
          if (‹paid› > 0) ‹None:nothing› else ‹None:nothing›
        }
      }
    ]],
    ["zoo/models/Order.scala"] = [[
      package zoo
      class Order
    ]],
  })
end

tests["Scala: members imported from an object"] = function()
  samples.check({
    ["src/main/scala/shop/Prices.scala"] = [[
      package shop

      object «Discount» {
        val «limit» = 1000
        def «reduce»(amount: Int): Int = amount
        object Rates { val «low» = 1 }
      }
    ]],
    ["src/main/scala/shop/Report.scala"] = [[
      package shop

      import shop.‹Discount›.‹reduce›
      import shop.Discount.{‹limit› => top}
      import shop.Discount.Rates.low
      import other.Discount.‹missing:nothing›

      object Report {
        def line(amount: Int): Int = ‹reduce›(amount) + ‹low› + ‹missing:nothing›
      }
    ]],
    ["src/main/scala/shop/Nearby.scala"] = [[
      package shop
      import ‹Discount›.‹limit›
      object Nearby { val doubled = ‹limit› * 2 }
    ]],
    ["src/main/scala/zoo/Discount.scala"] = [[
      package zoo
      object Discount { def reduce(amount: Int): Int = 0; val limit = 1; val low = 2; val missing = 3 }
    ]],
  })
end

tests["Scala: a type and its companion object in other files"] = function()
  samples.check({
    ["shop/Models.scala"] = [[
      package shop
      case class «Invoice:class»(total: Int)
      object «Invoice:object» { val limit = 1; class Line }
      object «Shape:shape object» { val limit = 1 }
      trait «Shape:trait»
      enum «Color:enum» { case Red }
      object «Color:color object» { val limit = 1 }
      case class «Solo»(total: Int)
      object «Only» { val limit = 1 }
      object Nested {
        class «Inner:inner class»
        object «Inner:inner object» { val limit = 1; def make(size: Int) = size }
        val one = ‹Inner:inner object›.limit
        val two: ‹Inner:inner class› = new ‹Inner:inner class›()
      }
    ]],
    ["shop/Nearby.scala"] = [[
      package shop
      object Nearby {
        val one = ‹Invoice:object›.limit + ‹Shape:shape object›.limit + ‹Color:color object›.limit + ‹Only›.limit
        val two: ‹Invoice:class› = new ‹Invoice:class›(1)
        val three = List[‹Invoice:class›](‹Invoice:class›(1), ‹Invoice:class›[Int](2))
        val four: ‹Shape:trait› = show(‹Invoice:object›, ‹Solo›)
        val six = Nested.‹Inner:inner object›.make(2) + Nested.‹Inner:inner object›.limit
        val seven = Nested.‹Inner:inner class›(1)
        def five(color: ‹Color:enum›): ‹Invoice:object›.Line = color match {
          case ‹Invoice:class›(one) => one
          case ‹Invoice:object›.limit => null
          case _: ‹Invoice:class› => null
        }
      }
      class Nearby extends ‹Shape:trait›
    ]],
    ["web/Main.scala"] = [[
      package web
      import shop.‹Invoice:class›
      import shop.‹Shape:shape object›.limit
      import shop.{Color => Paint}
      object Main {
        val one = ‹Invoice:object›.limit + ‹Paint:color object›.limit
        val two: ‹Invoice:class› = ‹Invoice:class›(1)
        val three: ‹Paint:enum› = null
      }
    ]],
  })
end

tests["Scala: a type and its companion object in the same file"] = function()
  samples.check({
    ["Main.scala"] = [[
      object «First:first object» { val limit = 1; def make: ‹First:first class› = new ‹First:first class›() }
      class «First:first class» { def limit = ‹First:first object›.limit }
      trait «Second:trait» { def limit = ‹Second:second object›.limit }
      object «Second:second object» { val limit = 1 }
      object Main extends ‹Second:trait› {
        val one: ‹First:first class› = show(‹First:first object›)
        val two = ‹Second:second object›.limit
      }
    ]],
  })
end

tests["Scala: inherited members and elements"] = function()
  samples.check({
    ["Models.scala"] = [[
      trait Saved {
        def «save»(): Unit = ()
      }
      class Line { val «price» = 1 }
      class Invoice(val «lines»: Seq[Line]) extends Saved {
        def store(): Unit = ‹save›()
      }
      class Other { def save(): Unit = (); val price = 2; val lines = 3 }
    ]],
    ["Main.scala"] = [[
      object Main {
        def run(invoice: Invoice): Unit = {
          invoice.‹save›()
          for (line <- invoice.‹lines›) line.‹price›
        }
      }
    ]],
  })
end

tests["Swift: members, extensions and cases"] = function()
  samples.check({
    ["Sources/Models.swift"] = [[
      protocol Saved { func «save»() }
      enum State { case «paid», open }
      struct Line { let «price:Line.price» = 1 }
      class Base { let «owner» = "" }
      final class «Invoice»: Base, Saved {
        var lines: [Line] = []
        let price = 2
        var «state»: State = .‹paid›
        func pay(using «method»: String) {
          print(‹method›)
          self.‹state› = .‹paid›
          ‹state› = .open
          print(‹owner›)
          for line in lines { print(line.‹price:Line.price›) }
        }
      }
    ]],
    ["Sources/Invoice+Print.swift"] = [[
      extension ‹Invoice› {
        func «describe»() -> String { ‹owner› }
      }
    ]],
    ["Sources/Main.swift"] = [[
      func run(invoice: ‹Invoice›, saved: Saved) {
        invoice.‹describe›()
        saved.‹save›()
        let made = ‹Invoice›()
        made.‹state›
        "text".‹describe:nothing›()
      }
    ]],
    ["Sources/Other.swift"] = [[
      class Other { var state = 1; func describe() {}; func save() {}; let owner = 1 }
    ]],
  })
end

tests["Scala: a name behind its package"] = function()
  samples.check({
    ["shop/money/Money.scala"] = [[
      package shop.money
      case class «Money:money_class»(amount: Int)
      object «Money:money_object» { val «zero» = 1; def «euro»(amount: Int) = amount }
    ]],
    ["one/Coin.scala"] = [[
      package one
      class «Coin:coin_class»
      object «Coin:coin_object» { val «unit» = 1 }
    ]],
    ["web/Main.scala"] = [[
      package web
      import one
      object Main {
        val a = one.‹Coin:coin_object›.‹unit›
        val b = shop.money.‹Money:money_object›.‹zero›
        val c = shop.money.‹Money:money_object›.‹euro›(2)
        val d: shop.money.‹Money:money_class› = new shop.money.‹Money:money_class›(1)
        val e = shop.money.‹Money:money_class›(1)
        def f(coin: one.‹Coin:coin_class›) = coin
      }
    ]],
    ["web/Plain.scala"] = [[
      package web
      object Plain {
        val a = one.‹Coin:coin_object›.‹unit›
        val b: one.‹Coin:coin_class› = null
      }
    ]],
    ["web/Imported.scala"] = [[
      package web
      import shop.money
      import two
      object Imported {
        val one = Seq(1)
        val a = money.‹Money:money_object›.‹zero›
        val b = one.‹Coin:nothing›
        val c = two.‹Money:nothing›.‹euro:nothing›
      }
    ]],
  })
end

tests["Scala: a package declared in a file outside its folder"] = function()
  samples.check({
    ["src/Money.scala"] = [[
      package one
      object «Money:money» { val «zero:zero» = 1 }
    ]],
    ["src/Bill.scala"] = [[
      package shop
      package two
      class «Bill:bill»(x: Int)
      object «Bill:bills» { def «make:make»(n: Int) = n }
    ]],
    ["src/Main.scala"] = [[
      package web
      import one.‹Money:money›
      import shop.two
      object Main extends Services {
        val a = one.‹Money:money›.‹zero:zero›
        val b = two.‹Bill:bills›.‹make:make›(2)
        val c: two.‹Bill:bill› = new shop.two.‹Bill:bill›(1)
        val d = money.‹zero:zero›
      }
    ]],
  })
end

tests["Scala: a member that both the class and its companion object have"] = function()
  samples.check({
    ["shop/Invoice.scala"] = [[
      package shop
      case class Invoice(«total:field»: Int) {
        def «show:method»() = this.‹total:field›
      }
      object Invoice {
        val «total:value» = 1
        def «show:function»() = this.‹total:value›
        val one = Invoice.‹total:value›
      }
    ]],
    ["shop/Main.scala"] = [[
      package shop
      object Main {
        val invoice = Invoice(1)
        val a = Invoice.‹total:value›
        val b = invoice.‹total:field›
        val c = Invoice.‹show:function›()
        val d = invoice.‹show:method›()
        val e = Invoice(2).‹total:field›
        val f = new Invoice(2).‹total:field›
        def g(other: Invoice) = other.‹total:field›
      }
    ]],
    ["web/Main.scala"] = [[
      package web
      import shop.Invoice.‹total:value›
      import shop.Invoice
      object Main { val a = Invoice.‹total:value› }
    ]],
  })
end

return tests
