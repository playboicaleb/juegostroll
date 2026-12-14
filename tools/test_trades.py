"""Exercise the actual Luau handlers against a simulated Roblox DataStore."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
services = root / "src/server/Services"
setup = r"""
local function clone(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k,v in t do out[k] = clone(v) end
    return out
end
local stores, failures = {}, {}
local function store(name)
    if stores[name] then return stores[name] end
    local db = {}
    function db:UpdateAsync(key,fn)
        if failures[key] then error("offline") end
        local value = fn(clone(self[key]))
        if value then self[key] = clone(value) end
        if failures.after and name == "SiestaTrades_v1" then error("timeout") end
        return clone(value)
    end
    stores[name] = db
    return db
end
local players = {}
function players:FindFirstChild(name) return self[name] end
local function player(name,id)
    local p = {Name=name,Parent=players,UserId=id}
    function p:IsA(t) return t == "Player" end
    function p:Kick() self.kicked = true end
    players[name] = p
    return p
end
local a,b,c = player("A",1),player("B",2),player("C",3)
local counter,send,discardMany = 0,nil,nil
local remote = {
    onServer=function(name,fn) if name == "PetAction" then send = fn elseif name == "DiscardPets" then discardMany = fn end end,
    fireClient=function(event,p,value)
        if event == "TradeState" then p.ui = clone(value) end
    end,
}
local modules = {SiestaRules=rules,Net=remote,GameConfig={MaxPets=20}}
local api = {
    RunService={IsStudio=function() return false end},Players=players, ReplicatedStorage={Modules=modules},
    DataStoreService={GetDataStore=function(_,name) return store(name) end},
    HttpService={GenerateGUID=function() counter+=1; return tostring(counter) end},
    PolicyService={GetPolicyInfoForPlayerAsync=function() return {IsPaidItemTradingAllowed=true} end}
}
local game = {GameId=10786550017,JobId="test",GetService=function(_,key) return api[key] end}
local task = {wait=function() end, spawn=function(f) f() end,delay=function() end}
local script = {Parent={}}
local function require(x) return x end
local function warn() end
"""
tests = r"""
trade:start()
local owner = player("Calepi19",402034317)
local db = store("SlimeFactory_v1")
db.p_402034317 = {pets={{uid="original"}},equipped={"original"}}
local gift = data.load(owner)
assert(#gift.pets==20 and #gift.equipped==0 and gift.pigGiftV1.pets[1].uid=="original")
for i,pet in gift.pets do
    assert(pet.id=="apple_pig" and pet.trait==(if i==1 then "taco+toro+crab+besito" else "taco+toro+crab"))
end
local special = gift.pets[1]
data.save(owner)
assert(#data.load(owner).pets==20)

for _,p in {a,b,c} do
    local profile = data.load(p)
    profile.pets = {{id="ronnie",uid=p.Name},{id="apple_pig",uid=p.Name.."2",stage=1}}
    trade:onPlayerAdded(p)
end
data.get(a).pets[1].trait = "taco+toro+crab"
send(a,"invite","B","-")
send(c,"accept","-",b.ui.token)
assert(not b.ui.active)
send(b,"accept","-",b.ui.token)
send(a,"offer","B",a.ui.token)
assert(#a.ui.mine==0)
send(a,"offer","A",a.ui.token)
send(b,"offer","B",b.ui.token)
local old = a.ui.token
send(a,"confirm","-",old)
send(b,"offer","B",b.ui.token)
send(b,"offer","B2",b.ui.token)
assert(not a.ui.ready)
send(a,"confirm","-",old)
assert(not a.ui.ready)
local current = a.ui.token
send(a,"confirm","-",current)
send(b,"confirm","-",current)
assert(not a.ui and not b.ui)
-- Crash after both prepares and decision, before either autosave.
local x,y = data.load(a),data.load(b)
assert(y.pets[2].trait == "taco+toro+crab")
assert(x.pets[1].uid == "B2" and x.pets[1].stage == 1 and y.pets[2].uid == "A")
data.save(a)
data.save(b)
failures.p_2 = true
assert(not data.exchange(a,b,{x.pets[1]},{y.pets[2]},"failed"))
failures.p_2 = nil
x,y = data.load(a),data.load(b)
assert(x.pets[1].uid == "B2" and y.pets[2].uid == "A")
failures.after = true
assert(not data.exchange(a,b,{x.pets[1]},{y.pets[2]},"timeout"))
assert(a.kicked and b.kicked)
data.release(a)
data.release(b)
failures.after = nil
assert(data.load(a).pets[1].uid == "A" and data.load(b).pets[2].uid == "B2")
send(c,"invite","A","-")
trade:onPlayerRemoving(c)
assert(not a.ui)
print("Trade confirmation, cancellation and interrupted saves passed")
local d,e = player("D",4),player("E",5)
for _,p in {d,e} do data.load(p); trade:onPlayerAdded(p) end
local giver,recipient = data.get(d),data.get(e)
for i=1,5 do table.insert(giver.pets,{id="ronnie",uid="pet"..i}) end
for i=1,17 do table.insert(recipient.pets,{id="apple_pig",uid="own"..i}) end
send(d,"invite","E","-")
send(e,"accept","-",e.ui.token)
send(e,"confirm","-",e.ui.token)
assert(not e.ui.ready)
for i=1,5 do send(d,"offer","pet"..i,d.ui.token) end
assert(#d.ui.mine==4 and #e.ui.mine==0)
send(d,"confirm","-",d.ui.token)
assert(not d.ui.ready and #giver.pets==5)
send(d,"offer","pet4",d.ui.token)
send(e,"confirm","-",e.ui.token)
assert(e.ui.ready and #recipient.pets==17)
local stale = e.ui.token
send(d,"offer","pet3",d.ui.token)
assert(not e.ui.ready and #d.ui.mine==2)
send(e,"confirm","-",stale)
assert(not e.ui.ready)
send(d,"confirm","-",d.ui.token)
assert(#giver.pets==5 and #recipient.pets==17)
send(e,"confirm","-",e.ui.token)
assert(not d.ui and not e.ui)
giver,recipient = data.load(d),data.load(e)
assert(#giver.pets==3 and #recipient.pets==19)
assert(recipient.pets[18].uid=="pet1" and recipient.pets[19].uid=="pet2")
assert(not data.exchange(d,e,{giver.pets[1],giver.pets[1]},{},"duplicate"))
assert(not data.exchange(d,e,{giver.pets[1],giver.pets[2]},{},"full"))
assert(data.exchange(d,e,{giver.pets[1],giver.pets[2]},{recipient.pets[18]},"twoForOne"))
assert(#data.load(d).pets==2 and #data.load(e).pets==20)
print("Multiple gifts, empty side, capacity, stale consent, recovery and 2-for-1 passed")
-- A full recipient can accept the original gift. Recovery also preserves binding.
trade:onPlayerAdded(owner)
send(owner,"invite","E","-")
send(e,"accept","-",e.ui.token)
send(owner,"offer",special.uid,owner.ui.token)
assert(#owner.ui.mine==1)
send(owner,"confirm","-",owner.ui.token)
send(e,"confirm","-",e.ui.token)
assert(not e.ui and not owner.ui)
local full = data.load(e)
local bound = full.pets[21]
assert(bound.uid==special.uid and bound.boundTo==e.UserId)
assert(rules.usedSlots(full.pets)==20 and #data.load(owner).pets==19)
send(e,"discard",bound.uid,"-")
discardMany(e,{bound.uid})
assert(#full.pets==21)
send(e,"invite","D","-")
send(d,"accept","-",d.ui.token)
send(e,"offer",bound.uid,e.ui.token)
assert(#e.ui.mine==0)
send(e,"cancel","-",e.ui.token)
assert(not data.exchange(e,d,{bound},{},"regift"))
assert(not rules.evolve(full,bound.uid))
local sample = {pets={bound,full.pets[1],full.pets[2]},equipped={}}
assert(not rules.evolve(sample,full.pets[1].uid))
assert(rules.adminPigs(full,20,true,function() error("full") end)==0)
discardMany(e,{bound.uid,full.pets[1].uid})
assert(#full.pets==20 and rules.usedSlots(full.pets)==19)
-- A recipient from before this update will have no boundTo in their save.
bound.boundTo=nil
data.save(e)
full=data.load(e)
assert(full.pets[20].boundTo==e.UserId and rules.usedSlots(full.pets)==19)
print("Gift binding, legacy load, full inventory and discard protection passed")
"""

if __name__ == "__main__":
    def module(path):
        return "(function()\n" + path.read_text() + "\nend)()\n"

    with tempfile.NamedTemporaryFile(mode="w", suffix=".luau") as f:
        f.write("local rules = " + module(root / "src/shared/SiestaRules.luau"))
        f.write(setup + "local data = " + module(services / "DataManager.luau"))
        f.write("script.Parent.DataManager = data\nlocal trade = " +
                module(services / "TradeService.luau") + tests)
        f.flush()
        subprocess.run(["luau", f.name], check=True)
