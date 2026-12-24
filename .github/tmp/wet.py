import sys
f=sys.argv[1]; s=open(f).read()
assert "await forecast(choice)" in s and "TimeInterval { 300 }" in s
s=s.replace("await forecast(choice)","Optional((\"x\", Forecast.wet()))").replace("TimeInterval { 300 }","TimeInterval { 15 }").replace("? 3600 : 1800 }","? 180 : 180 }")
s+='''
extension Forecast {
    static func wet() -> Forecast {
        var f = Forecast.example()
        f.hours = f.hours.map { var h = $0; h.condition = .rain; h.precipitation = 2; h.temperature = 6; return h }
        return f
    }
}
'''
open(f,'w').write(s)
