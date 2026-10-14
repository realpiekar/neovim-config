local check = require("occurrence_samples").check
local tests = {}

tests["values, functions and patterns"] = function()
  check("scala", [[
    object Main {
      def add(«total»: Int): Int = {
        val inner = xs.map(total => total + 1)
        ‹total› + inner
      }
      def other = total
    }
  ]], [[
    def show(xs: List[Int]) = {
      for { «total» <- xs; next = ‹total› + 1; if ‹total› > 1 } yield ‹total› + next
    }
    def other = for (total <- xs) yield total
  ]], [[
    def show(x: Any) = x match {
      case Invoice(count, «total», _) if ‹total› > count => ‹total›
      case total: Int => total
      case Total => total
    }
  ]], [[
    def show(«total»: Int) = s"a ${‹total› + 1} $‹total› total"
  ]], [[
    def show() = {
      var «total» = 0
      «total» += 1
      «total» = 2
      load(total = ‹total›)
    }
  ]])
end

tests["a bare name of the own member is the member"] = function()
  check("scala", [[
    case class Invoice(«total»: Int) extends Base(‹total›) {
      val double = ‹total› * 2
      def add(value: Int) = {
        val total = this.‹total› + value
        copy(‹total› = total)
      }
    }
    object Main { def show(invoice: Invoice) = invoice.‹total› + total }
  ]], [[
    trait Priced { def ‹total›: Int }
    class Invoice extends Base with Priced { def show = ‹total› }
    class Other { def show = total }
  ]], [[
    extension (value: Int)
      def twice = value * 2
      def ‹half› = value / 2
    def half = 1.‹half›
  ]])
end

tests["types and imports"] = function()
  check("scala", [[
    import a.b.‹Invoice›
    def load(kind: ‹Invoice›): List[‹Invoice›] = List(new ‹Invoice›(1))
  ]], [[
    import a.b.{Other => ‹Invoice›, Next}
    def load(kind: ‹Invoice›): Other = kind
  ]], [[
    class Box[‹A›](value: ‹A›) { def map[B](f: ‹A› => B): B = f(value) }
    class Other[A](value: A)
  ]])
end

tests["keywords, literals and comments are not names"] = function()
  check("scala", [[
    ×object Main ×{
      ×def add(value: Int) ×= ×this.value ×+ ×1 ×// value
      ×val name = ×"va×lue"
      ×var done = ×true
    }
  ]])
end

return tests
