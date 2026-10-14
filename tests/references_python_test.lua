local check = require("occurrence_samples").check
local tests = {}

tests["a local variable stays inside its function"] = function()
  check("python", [[
    total = 0

    def first(«total»):
        «total» = ‹total› + 1
        «total» += 2
        if ‹total›:
            print(f"{‹total›} total")
        return ‹total›

    def second():
        total = 5
        return total
  ]], [[
    «total» = 0

    def first(total):
        return total

    def second():
        return ‹total›
  ]])
end

tests["only functions, lambdas, comprehensions and classes are scopes"] = function()
  check("python", [[
    def report(rows):
        if rows:
            for «row» in rows:
                with open(‹row›) as handle:
                    pass
            try:
                ‹row›.close()
            except OSError as error:
                raise error
        return ‹row›
  ]], [[
    def report(row, rows):
        names = [‹row›.name for «row» in rows if ‹row›.active]
        return row
  ]], [[
    def report(«row»):
        names = [row.name for row in ‹row›.children]
        return {row for row in ‹row›}
  ]], [[
    def report(row):
        return sorted(row, key=lambda «row», other=row: ‹row›.name)
  ]], [[
    def report(rows):
        found = [«last» := row for row in rows]
        return ‹last›
  ]])
end

tests["every way to bind a name"] = function()
  check("python", [[
    def bind(pair):
        first, («total», *rest) = pair
        return ‹total›
  ]], [[
    def bind(first, *«total», **rest):
        return ‹total›
  ]], [[
    def bind(first: int, «total»: int = 1) -> int:
        return ‹total›
  ]], [[
    def bind():
        with open("a") as «total»:
            return ‹total›
  ]], [[
    def bind(value):
        match value:
            case Point(x=0, y=«total») if ‹total› > 1:
                return ‹total›
            case [1, *«total»]:
                return ‹total›
  ]], [[
    def bind():
        ‹total›: int
        «total» = 1
        del ‹total›
  ]], [[
    import os.path as ‹total›
    ‹total›.join("total")
  ]], [[
    from total import a as b, ‹total›
    ‹total›.join("total")
  ]])
end

tests["global and nonlocal reach the outer name"] = function()
  check("python", [[
    «total» = 0

    def add():
        global ‹total›
        «total» += 1

    def local():
        total = 1
        return total
  ]], [[
    def outer():
        «total» = 0
        def add():
            nonlocal ‹total›
            «total» += 1
        return ‹total›
    total = 1
  ]])
end

tests["names of a class are members, not variables"] = function()
  check("python", [[
    class Invoice(Base):
        «total»: int = 0
        double = ‹total› * 2

        def __init__(self, total):
            self.«total» = total

        def add(self, value):
            total = self.‹total› + value
            return total

    invoice = Invoice(‹total›=3)
    invoice.‹total›
  ]], [[
    class Invoice:
        total = 0

        def show(self):
            return ‹total›

    print(‹total›)
  ]], [[
    class Invoice:
        def ‹total›(self):
            return 1

        def show(self):
            return self.‹total›() + total()

    def total():
        pass
  ]])
end

tests["a keyword argument is not the variable"] = function()
  check("python", [[
    def show(«total»):
        return show(total=‹total›)
  ]], [[
    def show(total):
        return show(‹total›=total) + draw(‹total›=1)
  ]])
end

tests["functions, classes and unknown names"] = function()
  check("python", [[
    def ‹total›(total):
        return total

    ‹total›(1)
  ]], [[
    class ‹Invoice›(Base):
        pass

    def load(kind: ‹Invoice›) -> ‹Invoice›:
        return ‹Invoice›()
  ]], [[
    ‹print›(1)

    def show(print):
        print(2)

    def draw():
        ‹print›(3)
  ]])
end

tests["keywords, literals and comments are not names"] = function()
  check("python", [[
    ×def show(×_, value×)×:
        ×return ×1 ×+ ×"va×lue" ×if ×True ×else ×None  ×# va×lue
  ]], [[
    ×class A: ×pass
    ×from a ×import b
    ×for i ×in b×: ×continue
  ]])
end

return tests
