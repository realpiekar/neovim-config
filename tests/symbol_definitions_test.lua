local helpers = require("helpers")
local samples = require("definition_samples")

local tests = {}

tests["the place of a definition is the place of its name"] = function()
  local definition = samples.find("python", "class Invoice:\n    async def pay(self): ...\n")[2]
  helpers.equal({ 1, 14 }, { definition.row, definition.column })
end

tests["quotes around a name are left out"] = function()
  local definition = samples.find("swift", "func `default`() {}")[1]
  helpers.equal({ "default", 6 }, { definition.name, definition.column })
end

tests["a file with syntax errors gives the definitions around them"] = function()
  samples.check("python", [[
    class Invoice:
        def pay(self): pass

    def broken(:

    class Order: pass
  ]], [[
    class Invoice
    method Invoice.pay
    function broken
    class Order
  ]])
end

tests["python"] = function()
  samples.check("python", [[
    import os
    from decimal import Decimal
    TAX = Decimal("0.2")
    first, second = 1, 2
    type Money = Decimal

    @dataclass
    class Invoice(Base):
        total: Decimal
        RATE = 1

        def __init__(self, client):
            self.client, self.paid = client, False
            self.client.name = "x"
            local = 1

        @property
        def gross(self):
            def helper(): pass
            self.paid = True

        class Meta:
            ordering = 1

    if os.name:
        async def load(): pass
  ]], [[
    constant TAX
    variable first
    variable second
    type Money
    class Invoice
    field Invoice.total
    constant Invoice.RATE
    method Invoice.__init__
    field Invoice.client
    field Invoice.paid
    method Invoice.gross
    class Invoice.Meta
    field Invoice.Meta.ordering
    function load
  ]])
end

tests["swift"] = function()
  samples.check("swift", [[
    let limit = 10
    typealias Money = Decimal
    @MainActor final class Invoice<Item>: Base {
      @Published private(set) var total: Decimal = 0, tax: Int
      var gross: Int { let half = 1; return half }
      init(total: Decimal) { let copy = total }
      static func pay(_ amount: Int) async -> Int { func inner() {}; return 1 }
      enum State { case paid, open(Int); var paid: Bool { true } }
    }
    extension Invoice where Item: Equatable {
      func refund() {}
    }
    protocol Payable { associatedtype Item; var due: Int { get }; func settle() }
    actor Store { let items = { let first = 1; return first }() }
    struct Row: View { var body: some View { Text("a") } }
  ]], [[
    variable limit
    type Money
    class Invoice
    property Invoice.total
    property Invoice.tax
    property Invoice.gross
    method Invoice.init
    method Invoice.pay
    enum Invoice.State
    case Invoice.State.paid
    case Invoice.State.open
    property Invoice.State.paid
    method Invoice.refund
    protocol Payable
    type Payable.Item
    property Payable.due
    method Payable.settle
    actor Store
    property Store.items
    struct Row
    property Row.body
  ]])
end

tests["rust"] = function()
  samples.check("rust", [[
    const MAX: u32 = 1;
    pub struct Invoice<T> { pub total: T }
    enum State { Paid, Open(u32) }
    trait Payable { type Item; fn due(&self) -> u32; }
    impl<T> Invoice<T> { pub fn new() -> Self { let a = 1; fn inner() {} } }
    impl Payable for billing::Invoice<u32> { fn due(&self) -> u32 { 1 } }
    mod helpers { pub fn round() {} }
    macro_rules! say { () => {} }
  ]], [[
    constant MAX
    struct Invoice
    field Invoice.total
    enum State
    case State.Paid
    case State.Open
    trait Payable
    type Payable.Item
    method Payable.due
    method Invoice.new
    method Invoice.due
    module helpers
    function helpers.round
    macro say
  ]])
end

tests["go"] = function()
  samples.check("go", [[
    package billing
    const First, Second = 1, 2
    var client *Client
    type Money = int
    type Invoice struct { Total, Tax int; *Base }
    type Payable interface { Due() int }
    func (i *Invoice) Pay(amount int) { const rate = 1; var left int }
    func (l List[T]) Len() int { return 0 }
    func Load[T any](path string) {}
  ]], [[
    constant First
    constant Second
    variable client
    type Money
    struct Invoice
    field Invoice.Total
    field Invoice.Tax
    interface Payable
    method Payable.Due
    method Invoice.Pay
    method List.Len
    function Load
  ]])
end

tests["scala"] = function()
  samples.check("scala", [[
    package billing
    object Color extends Enumeration { val Red, Green = Value }
    object Main { val limit = 1; def run(): Unit = { val local = 1; def inner() = 2 } }
    case class Invoice(total: Int, private val tax: Int) { def gross = total + tax }
    class Service(client: Client, val name: String)
    trait Payable { type Item; def due: Int; val paid: Boolean }
    enum State { case Paid, Open; case Late(days: Int) }
    given ordering: Ordering[Int] = ???
    def topLevel(x: Int) = x
  ]], [[
    object Color
    field Color.Red
    field Color.Green
    object Main
    field Main.limit
    method Main.run
    class Invoice
    field Invoice.total
    field Invoice.tax
    method Invoice.gross
    class Service
    field Service.name
    trait Payable
    type Payable.Item
    method Payable.due
    field Payable.paid
    enum State
    case State.Paid
    case State.Open
    case State.Late
    object ordering
    function topLevel
  ]])
end

return tests
