local samples = require("navigation_samples")
local tests = {}

tests["Python: a name of the file wins over the project"] = function()
  samples.check({
    ["shop/pay.py"] = [[
      «LIMIT» = 3

      def «pay»(«amount», limit=‹LIMIT›):
          «total» = ‹amount› + ‹LIMIT›
          return ‹total›

      def main():
          return ‹pay›(‹amount›=2)
    ]],
    ["shop/other.py"] = [[
      LIMIT = 1
      total = 1
      def pay(amount): pass
    ]],
  })
end

tests["Python: imports lead to the defining file"] = function()
  samples.check({
    ["shop/__init__.py"] = [[
      from .models import ‹Invoice›
    ]],
    ["shop/models.py"] = [[
      class «Invoice»: pass
      class «Order»: pass
      def «load»(): pass
    ]],
    ["shop/main.py"] = [[
      import shop.models
      import shop.models as stored
      from shop import ‹Invoice›
      from .models import Order as renamed, ‹load›
      from os import ‹path:nothing›

      ‹Invoice›()
      ‹renamed:Order›()
      shop.models.‹load›()
      stored.‹load›()
      ‹path:nothing›.‹join:nothing›("a")
    ]],
    ["shop/all.py"] = [[
      from shop.models import *
      ‹Order›()
    ]],
    ["zoo/models.py"] = [[
      class Invoice: pass
      class Order: pass
      def load(): pass
    ]],
  })
end

tests["Python: the type of the receiver chooses the member"] = function()
  samples.check({
    ["shop/models.py"] = [[
      class Base:
          def «save»(self): pass

      class Invoice(Base):
          def __init__(self):
              self.«total» = 0

          def «pay:Invoice.pay»(self):
              self.‹total› += 1
              self.‹save›()
              return super().‹save›()

      class Order:
          def «pay:Order.pay»(self): pass
          def save(self): pass
          def last(self) -> Invoice: pass
    ]],
    ["shop/main.py"] = [[
      from shop.models import Invoice, Order

      def run(invoice: Invoice, orders: list[Order], order: "Order"):
          invoice.‹pay:Invoice.pay›()
          order.‹pay:Order.pay›()
          order.last().‹total›
          made = Invoice()
          made.‹save›()
          orders[0].‹pay:Order.pay›()
          for each in orders:
              each.‹pay:Order.pay›()
          "text".‹pay:nothing›()
    ]],
  })
end

tests["Python: an empty value and a guessed receiver prove nothing"] = function()
  samples.check({
    ["shop/models.py"] = [[
      class Invoice:
          def «pay»(self): pass

      class Order:
          kept = None
          size = 3
    ]],
    ["shop/main.py"] = [[
      chosen = None

      def run(something):
          chosen.‹pay›()
          something.kept.‹pay›()
          something.size.‹pay›()
    ]],
  })
end

return tests
