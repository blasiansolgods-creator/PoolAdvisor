-- Adapted from https://github.com/rucadomes/crazy8ball/blob/main/ruca
-- H selects group. F7 toggles the direct shot advisor.
do
 local t0=tick()
 while tick()-t0<90 do
  local pid=0
  pcall(function() pid=game.PlaceId end)
  if pid~=0 and pid~=107430170196919 and pid~=135602970454299 then break end
  local ok,ld=pcall(function() return game:IsLoaded() end)
  local lp=nil
  pcall(function() lp=game:GetService("Players").LocalPlayer end)
  local pg=nil
  if lp then pcall(function() pg=lp:FindFirstChild("PlayerGui") end) end
  if pid~=0 and (not ok or ld) and pg then break end
  task.wait(0.5)
 end
end
if game.PlaceId~=107430170196919 and game.PlaceId~=135602970454299 then return end
task.wait(1.5)
if _G.PoolTrainingHelper then pcall(_G.PoolTrainingHelper.Stop) end
local H={Enabled=true,Running=true,ShowCollisions=false,Version="pool-hub-2.3",Stats={},Group="Unknown"}
_G.PoolTrainingHelper=H
pcall(function() H.JobId=game.JobId H.PlaceId=game.PlaceId end)
H.Gone=function()
 local ok,gone=pcall(function()
  if game.JobId~=H.JobId or game.PlaceId~=H.PlaceId then return true end
  return game:GetService("Players").LocalPlayer==nil
 end)
 return (not ok) or gone==true
end
local MIRROR=false
local SIM_SLICE=0.0015
H.menuUntil=0
local REMOVE_HOLD=0.6
local STUDS_PER_INCH=0.16
local INF=math.huge
local atan2=math.atan2 or math.atan
local function clamp(v,a,b) if v<a then return a elseif v>b then return b end return v end
local function sign(v) if v>0 then return 1 elseif v<0 then return -1 end return 0 end
local C={
 R=1.125,Gravity=386.09,SlidingFriction=0.2,RollingFriction=0.0125,SideSpinDecel=10.9,BallRestitution=0.95,
 BallFrictionTable={{0,0.118},{20,0.072},{40,0.046},{80,0.022},{120,0.014},{200,0.01}},
 BallSlipEpsilon=1e-9,RailBySpeed={{20,0.9},{300,0.6}},RailFriction=0.2,
 RestSpeed=0.25,SlideEpsilon=1e-4,MaxShotSeconds=40,MaxEventsPerStep=200,MaxInstantHits=24,InstantHitSeconds=1e-7,ContactSlop=1e-5,
 SlateRestitution=0.6,SlateFriction=0.2,ClothHopLossSpeed=0,MinHopSpeed=8,FlatStrikeBounce=0.4,PerchSpeed=6,PerchSlideSpeed=6,
 AirStepSeconds=0.0004166666666666667,BallContactMicroseconds=200,BallContactReferenceSpeed=100,ClusterGapInches=0.02,
 SoftContactStep=2e-6,SoftContactMaxSeconds=0.003,SoftContactMaxHopInches=0.5,SoftContactSkinInches=0.05,FixedStep=0.004166666666666667,
 HalfLength=50,HalfWidth=25,JawRadius=0.3,FacingLength=1.6,CornerFacingDegrees=38,SideFacingDegrees=13,
 PocketShelfBallRadii=0.9,PocketTipMinDegrees=1.5,PocketDropDepth=5,PocketFunnelAccel=900,PocketDragPerSecond=5,PocketWallRestitution=0.25,
 MaxSpeed=440,MinSpeed=15,StickMass=19,BallMass=6,TipRestitution=0.73,MaxSpinOffset=0.5,
 PowerAnchors={{0.04,15},{0.1,27},{0.3,60},{0.5,100},{0.75,180},{1,440}},
 CueElevation=4,MaxElevation=60,JumpMaxStickSpeed=211,JumpCap=15,MinPowerToShoot=0.04
}
local DIAM=C.R*2
C.CushionHeight=0.8*DIAM
C.CornerMouth=2*DIAM
C.SideMouth=2.2*DIAM
C.CornerPocketRadius=C.CornerMouth/2
C.SidePocketRadius=C.SideMouth/2
C.SidePocketInset=C.SideMouth/2
C.CornerShelf=0.6666666666666666*DIAM
C.CushionNose=0.635*DIAM
local MASS_RATIO=C.BallMass/C.StickMass
do
 local e=math.rad(C.CueElevation)
 local v5=1+MASS_RATIO+2.5*math.sin(e)^2
 local v7=(math.sqrt(1-(1-((1-MASS_RATIO*C.TipRestitution)^2+MASS_RATIO*(1+C.TipRestitution)^2)/(1+MASS_RATIO)^2)/MASS_RATIO*v5)+1)/v5*math.cos(e)
 C.MinStickSpeed=C.MinSpeed/v7
 C.MaxStickSpeed=C.MaxSpeed/v7
end

local function anchorSpeed(p)
 local a=C.PowerAnchors
 if p<=a[1][1] then return a[1][2] end
 for i=2,#a do
  local c=a[i]
  if p<=c[1] then local q=a[i-1] return q[2]*(c[2]/q[2])^((p-q[1])/(c[1]-q[1])) end
 end
 return a[#a][2]
end
local function powerShare(p)
 return clamp((anchorSpeed(clamp(p,0,1))-C.MinSpeed)/(C.MaxSpeed-C.MinSpeed),0,1)
end

local function newBall(id,x,y)
 return {id=id,x=x,y=y,z=0,vx=0,vy=0,vz=0,wx=0,wy=0,wz=0,pocketed=false,offTable=false,falling=false,pocket=nil,tip=nil}
end
local function ballSpeed(b) return math.sqrt(b.vx*b.vx+b.vy*b.vy) end
local function isMoving(b)
 if b.pocketed then return b.falling end
 return b.vx~=0 or b.vy~=0 or b.wx~=0 or b.wy~=0 or b.z>0 or b.vz~=0
end
local function stopBall(b) b.vx=0 b.vy=0 b.vz=0 b.wx=0 b.wy=0 b.wz=0 end
local function kinetic(b,mass,g)
 if b.pocketed then return 0 end
 return (b.vx*b.vx+b.vy*b.vy+b.vz*b.vz)*0.5+(g or 0)*b.z+mass*0.2*(b.wx*b.wx+b.wy*b.wy+b.wz*b.wz)
end

local function isAirborne(b) return not b.pocketed and (b.z>0 or b.vz>0) end
local function landingTime(h,vz)
 local g=C.Gravity
 return (vz+math.sqrt(math.max(0,vz*vz+2*g*math.max(h,0))))/g
end
local function fly(b,dt)
 local g=C.Gravity
 local lt=landingTime(b.z,b.vz)
 local ft=math.min(lt,dt)
 b.x=b.x+b.vx*ft b.y=b.y+b.vy*ft
 if lt<=dt then b.vz=b.vz-g*lt b.z=0
 else b.z=math.max(0,b.z+b.vz*ft-0.5*g*ft*ft) b.vz=b.vz-g*ft end
 return ft
end
local function slate(b,impact,force,rest,fric)
 local bounce=(rest or C.SlateRestitution)*impact-C.ClothHopLossSpeed
 local should=C.MinHopSpeed<=bounce
 b.z=0 b.vz=0
 if not (should or force) then return false end
 local eff=impact+(should and bounce or 0)
 local sx=b.vx-C.R*b.wy
 local sy=b.vy+C.R*b.wx
 local ss=math.sqrt(sx*sx+sy*sy)
 if C.SlideEpsilon<ss then
  local fi=math.min(ss/3.5,(fric or C.SlateFriction)*eff)
  local dx,dy=sx/ss,sy/ss
  b.vx=b.vx-fi*dx b.vy=b.vy-fi*dy
  b.wx=b.wx-fi*2.5*dy/C.R b.wy=b.wy+fi*2.5*dx/C.R
 end
 if should then b.vz=bounce end
 return should
end

local function segmentTOI(x,y,vx,vy,r,s,maxT)
 local nv=vx*s.nx+vy*s.ny
 if nv>=0 then return nil end
 local d=(x-s.ax)*s.nx+(y-s.ay)*s.ny
 if d<0 then return nil end
 local t
 if d<=r then t=0 else t=(d-r)/-nv end
 if maxT<t then return nil end
 local cx=x+vx*t-r*s.nx
 local cy=y+vy*t-r*s.ny
 local sx,sy=s.bx-s.ax,s.by-s.ay
 local p=((cx-s.ax)*sx+(cy-s.ay)*sy)/(sx*sx+sy*sy)
 if p>=0 and p<=1 then return t end
 return nil
end
local function pointTOI(x,y,vx,vy,ra,px,py,rb,maxT)
 local ox,oy=x-px,y-py
 local vd=(ox*vx+oy*vy)*2
 if vd>=0 then return nil,0,0 end
 local vs=vx*vx+vy*vy
 if vs<=0 then return nil,0,0 end
 local cr=ra+rb
 local ds=ox*ox+oy*oy-cr*cr
 local t
 if ds<=0 then t=0 else
  local disc=vd*vd-vs*4*ds
  if disc<0 then return nil,0,0 end
  t=(-vd-math.sqrt(disc))/(vs*2)
 end
 if maxT<t then return nil,0,0 end
 local nx,ny=x+vx*t-px,y+vy*t-py
 local nl=math.sqrt(nx*nx+ny*ny)
 if nl<1e-12 then return nil,0,0 end
 return t,nx/nl,ny/nl
end
local function circleTOI(x,y,vx,vy,cx,cy,cvx,cvy,r,maxT)
 local ox,oy=x-cx,y-cy
 local rx,ry=vx-cvx,vy-cvy
 local vd=(ox*rx+oy*ry)*2
 if vd>=0 then return nil end
 local vs=rx*rx+ry*ry
 if vs<=0 then return nil end
 local cr=r*2
 local ds=ox*ox+oy*oy-cr*cr
 local t
 if ds<=0 then t=0 else
  local disc=vd*vd-vs*4*ds
  if disc<0 then return nil end
  t=(-vd-math.sqrt(disc))/(vs*2)
 end
 if maxT>=t then return t end
 return nil
end
local function sphereTOI(x,y,z,vx,vy,vz,sx,sy,sz,svx,svy,svz,r,maxT)
 local ox,oy,oz=x-sx,y-sy,z-sz
 local rx,ry,rz=vx-svx,vy-svy,vz-svz
 local vd=(ox*rx+oy*ry+oz*rz)*2
 if vd>=0 then return nil end
 local vs=rx*rx+ry*ry+rz*rz
 if vs<=0 then return nil end
 local cr=r*2
 local ds=ox*ox+oy*oy+oz*oz-cr*cr
 local t
 if ds<=0 then t=0 else
  local disc=vd*vd-vs*4*ds
  if disc<0 then return nil end
  t=(-vd-math.sqrt(disc))/(vs*2)
 end
 if maxT>=t then return t end
 return nil
end

local function buildTable()
 local g={halfLength=C.HalfLength,halfWidth=C.HalfWidth,pocketsOpen=true,segments={},points={},pockets={}}
 local hl,hw=g.halfLength,g.halfWidth
 local cm=C.CornerMouth/1.4142135623730951
 local sm=C.SideMouth/2
 local ca=math.rad(C.CornerFacingDegrees)
 local sa=math.rad(C.SideFacingDegrees)
 local cs=C.CornerShelf/1.4142135623730951
 local cpr=C.CornerPocketRadius
 local shx,shy=-cm-cs,-cs
 local proj=shx*math.cos(ca)+shy*math.sin(ca)
 local cfl=-proj-math.sqrt(proj*proj-(shx*shx+shy*shy-cpr*cpr))
 local function seg(ax,ay,bx,by,nx,ny) g.segments[#g.segments+1]={ax=ax,ay=ay,bx=bx,by=by,nx=nx,ny=ny} end
 local function pt(x,y,r) g.points[#g.points+1]={x=x,y=y,radius=r} end
 local function facing(x,y,dx,dy,nx,ny,len)
  len=len or C.FacingLength
  local ex,ey=x+dx*len,y+dy*len
  seg(x,y,ex,ey,nx,ny)
  pt(x,y,0)
  pt(ex,ey,C.JawRadius)
 end
 for _,side in ipairs({1,-1}) do
  seg(-hl+cm,side*hw,-sm,side*hw,0,-side)
  seg(sm,side*hw,hl-cm,side*hw,0,-side)
  facing(-sm,side*hw,-math.sin(sa),side*math.cos(sa),math.cos(sa),side*math.sin(sa))
  facing(sm,side*hw,math.sin(sa),side*math.cos(sa),-math.cos(sa),side*math.sin(sa))
  for _,dir in ipairs({1,-1}) do
   facing(dir*(hl-cm),side*hw,dir*math.cos(ca),side*math.sin(ca),dir*math.sin(ca),-side*math.cos(ca),cfl)
  end
 end
 for _,side in ipairs({1,-1}) do
  seg(side*hl,-hw+cm,side*hl,hw-cm,-side,0)
  for _,dir in ipairs({1,-1}) do
   facing(side*hl,dir*(hw-cm),side*math.sin(ca),dir*math.cos(ca),-side*math.cos(ca),dir*math.sin(ca),cfl)
  end
 end
 local px,py=hl+cs,hw+cs
 local spr=C.SidePocketRadius
 g.pockets={
  {id=1,x=-px,y=py,radius=cpr},{id=2,x=0,y=hw+C.SidePocketInset,radius=spr},{id=3,x=px,y=py,radius=cpr},
  {id=4,x=px,y=-py,radius=cpr},{id=5,x=0,y=-hw-C.SidePocketInset,radius=spr},{id=6,x=-px,y=-py,radius=cpr}
 }
 return g
end
local GEO=buildTable()
local LARGEST_POCKET=math.max(C.CornerPocketRadius,C.SidePocketRadius)
local function containsCenter(g,x,y,pad)
 pad=pad or 0
 return math.abs(x)<=g.halfLength+pad and math.abs(y)<=g.halfWidth+pad
end
local function openingAt(g,x,y)
 if not (math.abs(x)<g.halfLength-LARGEST_POCKET and math.abs(y)<g.halfWidth-LARGEST_POCKET) then
  for _,p in ipairs(g.pockets) do
   local ox,oy=x-p.x,y-p.y
   if math.sqrt(ox*ox+oy*oy)<=p.radius then return p end
  end
 end
 return nil
end
local SHELF_DISTANCE=C.PocketShelfBallRadii*C.R+C.CornerShelf/1.4142135623730951
local function pocketAt(g,x,y)
 if math.abs(x)<g.halfLength-LARGEST_POCKET and math.abs(y)<g.halfWidth-LARGEST_POCKET then return nil end
 local nd,np=INF,nil
 for _,p in ipairs(g.pockets) do
  local ox,oy=x-p.x,y-p.y
  local d=math.sqrt(ox*ox+oy*oy)
  if d<=p.radius then return p end
  if d<nd then nd=d np=p end
 end
 if not containsCenter(g,x,y,SHELF_DISTANCE) then return np end
 return nil
end

local function clampSpin(sx,sy)
 local m=C.MaxSpinOffset
 local l=math.max(math.abs(sx),math.abs(sy))
 if l==0 then return 0,0 end
 local nx,ny=sx/l,sy/l
 local nm=math.sqrt(nx*nx+ny*ny)
 if m/nm<l then return nx/nm*m,ny/nm*m end
 return sx,sy
end
local function stickSpeedForPower(power,elev)
 local ef=clamp(((elev or C.CueElevation)-C.CueElevation)/(C.JumpCap-C.CueElevation),0,1)
 local mx=C.MaxStickSpeed+(C.JumpMaxStickSpeed-C.MaxStickSpeed)*ef
 return C.MinStickSpeed+(mx-C.MinStickSpeed)*powerShare(power)
end
local function strike(b,shot)
 local R=C.R
 local sx,sy=0,0
 if shot.spin then sx,sy=clampSpin(shot.spin.x,shot.spin.y) end
 local elev=math.rad(clamp(shot.elevation or C.CueElevation,0,C.MaxElevation))
 local ec,es=math.cos(elev),math.sin(elev)
 local rem=math.sqrt(1-sx*sx-sy*sy)
 local eff=math.min(elev,math.rad(C.CueElevation))
 local vspin=sy*ec-rem*math.sin(eff)
 local m=MASS_RATIO
 local impactFactor=1+m+(sx*sx+vspin*vspin)*2.5
 local e=C.TipRestitution
 local energy=1-(1-((1-m*e)^2+m*(1+e)^2)/(1+m)^2)/m*impactFactor
 local impact=stickSpeedForPower(shot.power,math.deg(elev))*(math.sqrt(math.max(0,energy))+1)/impactFactor
 local hs=impact*ec
 local dx,dy=math.cos(shot.angle),math.sin(shot.angle)
 b.vx=dx*hs b.vy=dy*hs b.vz=0 b.z=0
 local sf=2.5*impact/R
 local top=sf*vspin
 b.wx=-dy*top
 b.wy=dx*top
 b.wz=sf*sx*ec
 local jf=clamp((math.deg(elev)-C.CueElevation)/(C.JumpCap-C.CueElevation),0,1)
 local sr=C.SlateRestitution*(C.FlatStrikeBounce+(1-C.FlatStrikeBounce)*jf)
 slate(b,impact*es,false,sr,C.SlateFriction*jf)
 return hs
end

local function ballFriction(speed)
 local t=C.BallFrictionTable
 if speed<=t[1][1] then return t[1][2] end
 for i=2,#t do
  local c=t[i]
  if speed<=c[1] then local p=t[i-1] return p[2]+(speed-p[1])/(c[1]-p[1])*(c[2]-p[2]) end
 end
 return t[#t][2]
end
local function frictionImpulse(vx,vy,sx,sy,sz,nx,ny,imp)
 local R=C.R
 local slx=-vx*ny+vy*nx+R*sz
 local sly=R*(sx*ny-sy*nx)
 local ss=math.sqrt(slx*slx+sly*sly)
 if ss>C.BallSlipEpsilon then
  local f=math.min(ballFriction(ss)*imp,ss/7)
  return -f*slx/ss,-f*sly/ss
 end
 return 0,0
end
local contactStiffness,restitutionDamping=0,0
local function groupEnergy(balls)
 local e=0
 for _,b in ipairs(balls) do e=e+kinetic(b,C.R) end
 return e
end
local function resolveContacts(balls,ballA,ballB)
 local R=C.R
 local n=#balls
 local step=C.SoftContactStep
 local half=step*0.5
 local maxSteps=math.max(1,math.floor(C.SoftContactMaxSeconds/step+0.5))
 local skin=C.SoftContactSkinInches
 local dia=R*2
 local dia2=dia*dia
 local cd=dia+skin
 local cd2=cd*cd
 local k,damp=contactStiffness,restitutionDamping
 local px,py,vx,vy,sx,sy,sz={},{},{},{},{},{},{}
 for i,b in ipairs(balls) do px[i]=b.x py[i]=b.y vx[i]=b.vx vy[i]=b.vy sx[i]=b.wx sy[i]=b.wy sz[i]=b.wz end
 local e0=groupEnergy(balls)
 local total=math.sqrt(e0*2)
 local rebuild
 if total>0 then rebuild=math.max(1,math.floor(skin/(total*2*step))) else rebuild=maxSteps end
 local pf,ps,acc,cnx,cny={},{},{},{},{}
 local dvx,dvy={},{}
 for i=1,n do dvx[i]=0 dvy[i]=0 end
 local count,stepIndex,counter,had=0,0,0,false
 local function rebuildPairs()
  count=0
  for i=1,n do
   local fx,fy=px[i],py[i]
   for j=i+1,n do
    local dx,dy=px[j]-fx,py[j]-fy
    if dx*dx+dy*dy<cd2 then count=count+1 pf[count]=i ps[count]=j acc[count]=0 end
   end
  end
 end
 rebuildPairs()
 while true do
  for i=1,n do dvx[i]=0 dvy[i]=0 end
  local active=count
  local hits=0
  for c=1,active do
   local i,j=pf[c],ps[c]
   local dx,dy=px[j]-px[i],py[j]-py[i]
   local d2=dx*dx+dy*dy
   if d2<dia2 then
    hits=hits+1
    local d=math.sqrt(d2)
    local nx,ny=dx/d,dy/d
    local ov=dia-d
    local orr=math.sqrt(ov)
    local rv=(vx[i]-vx[j])*nx+(vy[i]-vy[j])*ny
    local imp=k*ov*orr+damp*math.sqrt(orr)*rv
    if imp<0 then imp=0 end
    acc[c]=imp cnx[c]=nx cny[c]=ny
    dvx[i]=dvx[i]-imp*nx dvy[i]=dvy[i]-imp*ny
    dvx[j]=dvx[j]+imp*nx dvy[j]=dvy[j]+imp*ny
   else acc[c]=0 end
  end
  if stepIndex>0 then
   for i=1,n do vx[i]=vx[i]+half*dvx[i] vy[i]=vy[i]+half*dvy[i] end
   if hits==0 then
    if had then break end
   else
    had=true
    for c=1,active do
     local imp=acc[c]
     if imp>0 then
      local i,j=pf[c],ps[c]
      local nx,ny=cnx[c],cny[c]
      local fx,fy=frictionImpulse(vx[i]-vx[j],vy[i]-vy[j],sx[i]+sx[j],sy[i]+sy[j],sz[i]+sz[j],nx,ny,imp*step)
      if fx~=0 or fy~=0 then
       local ux,uy=-ny*fx,nx*fx
       vx[i]=vx[i]+ux vy[i]=vy[i]+uy vx[j]=vx[j]-ux vy[j]=vy[j]-uy
       local wx=ny*2.5*fy/R
       local wy=nx*-2.5*fy/R
       local wz=2.5*fx/R
       sx[i]=sx[i]+wx sy[i]=sy[i]+wy sz[i]=sz[i]+wz
       sx[j]=sx[j]+wx sy[j]=sy[j]+wy sz[j]=sz[j]+wz
      end
     end
    end
   end
  end
  if maxSteps<=stepIndex then break end
  stepIndex=stepIndex+1
  for i=1,n do
   local nvx=vx[i]+half*dvx[i]
   local nvy=vy[i]+half*dvy[i]
   vx[i]=nvx vy[i]=nvy
   px[i]=px[i]+step*nvx py[i]=py[i]+step*nvy
  end
  counter=counter+1
  if rebuild<=counter then counter=0 rebuildPairs() end
 end
 for i,b in ipairs(balls) do b.x=px[i] b.y=py[i] b.vx=vx[i] b.vy=vy[i] b.wx=sx[i] b.wy=sy[i] b.wz=sz[i] end
 for _=1,4 do
  local ok=true
  for i=1,n do
   local a=balls[i]
   for j=i+1,n do
    local b=balls[j]
    local dx,dy=b.x-a.x,b.y-a.y
    local d=math.sqrt(dx*dx+dy*dy)
    local md=dia+C.ContactSlop
    if d<md and d>1e-12 then
     local corr=(md-d)/2
     a.x=a.x-dx/d*corr a.y=a.y-dy/d*corr
     b.x=b.x+dx/d*corr b.y=b.y+dy/d*corr
     ok=false
    end
   end
  end
  if ok then break end
 end
 local e1=groupEnergy(balls)
 if e0<e1 then
  local ax,ay=0,0
  for _,b in ipairs(balls) do ax=ax+b.vx ay=ay+b.vy end
  ax=ax/n ay=ay/n
  local rel=0
  for _,b in ipairs(balls) do local rx,ry=b.vx-ax,b.vy-ay rel=rel+0.5*(rx*rx+ry*ry) end
  local ex=e1-e0
  local sc=0
  if ex<rel then sc=math.sqrt((rel-ex)/rel) end
  for _,b in ipairs(balls) do b.vx=ax+(b.vx-ax)*sc b.vy=ay+(b.vy-ay)*sc end
 end
 return stepIndex*step
end
do
 local cdur=C.BallContactMicroseconds*1e-6/2.9432
 contactStiffness=math.sqrt(0.25/(C.BallContactReferenceSpeed*cdur*cdur*cdur*cdur*cdur))
 local ref=C.BallContactReferenceSpeed
 local function rest(d)
  restitutionDamping=d
  local a=newBall(0,0,0)
  local b=newBall(1,2*C.R,0)
  a.vx=ref
  resolveContacts({a,b},a,b)
  return (b.vx-a.vx)/ref
 end
 local target=C.BallRestitution
 if rest(0)<=target then restitutionDamping=0 else
  local lo,hi=0,math.sqrt(contactStiffness)
  while target<rest(hi) do lo=hi hi=hi*2 end
  for _=1,48 do
   local mid=(lo+hi)/2
   if target<rest(mid) then lo=mid else hi=mid end
  end
  restitutionDamping=(lo+hi)/2
 end
end
local function clusterTouches(balls,a,b,ex)
 local md=2*C.R+C.ClusterGapInches
 local md2=md*md
 for _,x in ipairs(balls) do
  if x~=a and x~=b and not x.pocketed and not (ex and ex[x]) then
   local ax,ay=x.x-a.x,x.y-a.y
   local bx,by=x.x-b.x,x.y-b.y
   if ax*ax+ay*ay<=md2 or bx*bx+by*by<=md2 then return true end
  end
 end
 return false
end
local function clusterGather(balls,a,b,g,ex,ignoredBall)
 local R=C.R
 local mct=C.SoftContactMaxSeconds
 local inc={[a]=true,[b]=true}
 local cl={a,b}
 local energy=kinetic(a,R)+kinetic(b,R)
 local expanded=true
 while expanded do
  local ss=math.sqrt(2*energy)
  expanded=false
  for _,x in ipairs(balls) do
   if not (inc[x] or x.pocketed or (ex and ex[x])) then
    local sr=2*R+math.max(C.ClusterGapInches,(ss+ballSpeed(x))*mct)
    for _,c in ipairs(cl) do
     local dx,dy=x.x-c.x,x.y-c.y
     if dx*dx+dy*dy<=sr*sr then
      inc[x]=true cl[#cl+1]=x energy=energy+kinetic(x,R) expanded=true
      break
     end
    end
   end
  end
 end
 for _,x in ipairs(cl) do if x~=ignoredBall and isAirborne(x) then return nil end end
 local margin=math.max(R,C.CornerPocketRadius,C.SidePocketRadius)+math.sqrt(2*energy)*mct
 for _,x in ipairs(cl) do
  if math.abs(x.x)+margin>=g.halfLength or math.abs(x.y)+margin>=g.halfWidth then return nil end
 end
 local out={}
 for _,x in ipairs(balls) do if inc[x] then out[#out+1]=x end end
 return out
end

local function integrateFalling(b,dt,p)
 b.vz=b.vz-C.Gravity*dt
 b.z=b.z+b.vz*dt
 if p then
  local ox,oy=b.x-p.x,b.y-p.y
  local d=math.sqrt(ox*ox+oy*oy)
  if d>1e-6 then
   b.vx=b.vx-ox/d*C.PocketFunnelAccel*dt
   b.vy=b.vy-oy/d*C.PocketFunnelAccel*dt
  end
 end
 local drag=math.max(0,1-C.PocketDragPerSecond*dt)
 b.vx=b.vx*drag b.vy=b.vy*drag
 b.x=b.x+b.vx*dt b.y=b.y+b.vy*dt
 if p then
  local ox,oy=b.x-p.x,b.y-p.y
  local d=math.sqrt(ox*ox+oy*oy)
  local wr=math.max(p.radius-C.R,0)
  if wr<d and d>1e-6 then
   local dx,dy=ox/d,oy/d
   b.x=p.x+dx*wr b.y=p.y+dy*wr
   local out=b.vx*dx+b.vy*dy
   if out>0 then
    b.vx=b.vx-(1+C.PocketWallRestitution)*out*dx
    b.vy=b.vy-(1+C.PocketWallRestitution)*out*dy
   end
  end
 end
 if b.z>-C.PocketDropDepth then return end
 b.z=-C.PocketDropDepth
 stopBall(b)
 b.falling=false
 b.tip=nil
end
local function integrateTip(b,dt,p)
 local t=b.tip
 if not t then return end
 local R,g=C.R,C.Gravity
 t.px=t.px+b.vx*dt t.py=t.py+b.vy*dt
 t.omega=t.omega+5*g/(7*R)*math.sin(t.theta)*dt
 t.theta=t.theta+t.omega*dt
 local s,c=math.sin(t.theta),math.cos(t.theta)
 b.x=t.px+R*s*t.nx b.y=t.py+R*s*t.ny b.z=R*(c-1)
 b.wx=-t.ny*t.omega b.wy=t.nx*t.omega
 if R*t.omega*t.omega<g*c and t.theta<math.pi/2 then return end
 local as=R*t.omega
 b.vx=b.vx+t.nx*as*c b.vy=b.vy+t.ny*as*c b.vz=-as*s
 b.tip=nil
 if p then b.pocket=p.id end
end
local function leaveTable(b)
 b.pocketed=true b.offTable=true b.falling=false b.pocket=nil b.tip=nil
end
local integrateBall
integrateBall=function(b,dt,g)
 if b.pocketed then
  local p=b.pocket and g.pockets[b.pocket] or nil
  if b.tip then integrateTip(b,dt,p) elseif b.falling then integrateFalling(b,dt,p) end
 elseif b.z<=0 and b.vz<=0 then
  local R,grav=C.R,C.Gravity
  local sf,rf=C.SlidingFriction,C.RollingFriction
  local slx=b.vx-R*b.wy
  local sly=b.vy+R*b.wx
  local ss=math.sqrt(slx*slx+sly*sly)
  local remaining
  if C.SlideEpsilon<ss then
   local dx,dy=slx/ss,sly/ss
   local st
   if sf>0 then st=ss/(3.5*sf*grav) else st=INF end
   local tt=math.min(st,dt)
   local ac=-sf*grav
   local aa=2.5*sf*grav/R
   b.x=b.x+b.vx*tt+0.5*ac*dx*tt*tt
   b.y=b.y+b.vy*tt+0.5*ac*dy*tt*tt
   b.vx=b.vx+ac*dx*tt b.vy=b.vy+ac*dy*tt
   b.wx=b.wx-aa*dy*tt b.wy=b.wy+aa*dx*tt
   remaining=dt-tt
   if st<=dt then b.wx=-b.vy/R b.wy=b.vx/R end
  else remaining=dt end
  if remaining>0 then
   local sp=math.sqrt(b.vx*b.vx+b.vy*b.vy)
   if sp>0 then
    local de=rf*grav
    local stop
    if de>0 then stop=sp/de else stop=INF end
    local tt=math.min(stop,remaining)
    local dx,dy=b.vx/sp,b.vy/sp
    b.x=b.x+b.vx*tt-0.5*de*dx*tt*tt
    b.y=b.y+b.vy*tt-0.5*de*dy*tt*tt
    if stop<=remaining then b.vx=0 b.vy=0 else b.vx=b.vx-de*dx*tt b.vy=b.vy-de*dy*tt end
   end
   b.wx=-b.vy/R b.wy=b.vx/R
  end
  if b.wz~=0 then b.wz=b.wz-sign(b.wz)*math.min(math.abs(b.wz),C.SideSpinDecel*dt) end
  local sp=math.sqrt(b.vx*b.vx+b.vy*b.vy)
  local ax=b.vx-R*b.wy
  local ay=b.vy+R*b.wx
  if sp<C.RestSpeed and math.sqrt(ax*ax+ay*ay)<C.SlideEpsilon then b.vx=0 b.vy=0 b.wx=0 b.wy=0 end
 else
  local ft=fly(b,dt)
  if ft<dt then
   if not openingAt(g,b.x,b.y) then
    if containsCenter(g,b.x,b.y,C.R) then
     slate(b,-b.vz,true)
     integrateBall(b,dt-ft,g)
    else leaveTable(b) end
   end
  end
 end
end
local function railRestitution(speed)
 local t=C.RailBySpeed
 if speed<=t[1][1] then return t[1][2] end
 for i=2,#t do
  local u=t[i]
  if speed<=u[1] then local l=t[i-1] return l[2]+(speed-l[1])/(u[1]-l[1])*(u[2]-l[2]) end
 end
 return t[#t][2]
end
local function resolveRail(b,nx,ny,rest,fric)
 local R=C.R
 local nh=C.CushionNose/R-1
 local nz=math.sqrt(1-nh*nh)
 local tx=-ny
 local ns=b.vx*nx+b.vy*ny
 if ns>=0 then return 0 end
 local ts=b.vx*tx+b.vy*nx
 local nsp=b.wx*nx+b.wy*ny
 local tsp=b.wx*tx+b.wy*nx
 local side=b.wz
 local impact=-ns
 local ti=ts-R*(nz*side+nh*nsp)
 local ni=nh*ns+R*tsp
 local slip=math.sqrt(ti*ti+ni*ni)
 local mfi=(rest+1)*nz*impact
 local ix,iy=0,0
 if slip>0 then
  local fi=math.min(slip/3.5,fric*mfi)
  iy=-fi*ti/slip
  ix=-fi*ni/slip
 end
 local nns=ns+(mfi*nz+ix*nh)
 local nts=ts+iy
 local nnsp=nsp-2.5*nh*iy/R
 local ntsp=tsp+ix*2.5/R
 local nside=side-nz*2.5*iy/R
 local rn=math.abs(nns)
 b.vx=rn*nx+nts*tx b.vy=rn*ny+nts*nx
 b.wx=nnsp*nx+ntsp*tx b.wy=nnsp*ny+ntsp*nx
 b.wz=nside
 return impact
end
local function resolveBalls3D(a,b,rest)
 local R=C.R
 rest=rest or C.BallRestitution
 local aG=not isAirborne(a)
 local bG=not isAirborne(b)
 local ox,oy,oz=b.x-a.x,b.y-a.y,b.z-a.z
 local d=math.sqrt(ox*ox+oy*oy+oz*oz)
 if d<1e-12 then return 0 end
 local nx,ny,nz=ox/d,oy/d,oz/d
 local rn=(a.vx-b.vx)*nx+(a.vy-b.vy)*ny+(a.vz-b.vz)*nz
 if rn<=0 then return 0 end
 local g=C.Gravity
 local perch=nil
 local psx,psy=0,0
 local total=kinetic(a,R,g)+kinetic(b,R,g)
 local er
 if math.abs(nz)>0.5 and rn<C.PerchSpeed then
  local vd=nz<0 and -1 or 1
  if nz<0 then perch=a else perch=b end
  local sx,sy=vd*nx,vd*ny
  local sl=math.sqrt(sx*sx+sy*sy)
  if sl<1e-6 then sx=1 sy=0 sl=1 end
  psx=sx/sl*C.PerchSlideSpeed psy=sy/sl*C.PerchSlideSpeed
  er=0
 else er=rest end
 local ni=(1+er)*rn/2
 a.vx=a.vx-ni*nx a.vy=a.vy-ni*ny a.vz=a.vz-ni*nz
 b.vx=b.vx+ni*nx b.vy=b.vy+ni*ny b.vz=b.vz+ni*nz
 local sx,sy,sz=a.wx+b.wx,a.wy+b.wy,a.wz+b.wz
 local slx=a.vx-b.vx+R*(sy*nz-sz*ny)
 local sly=a.vy-b.vy+R*(sz*nx-sx*nz)
 local slz=a.vz-b.vz+R*(sx*ny-sy*nx)
 local nsl=slx*nx+sly*ny+slz*nz
 local tx,ty,tz=slx-nsl*nx,sly-nsl*ny,slz-nsl*nz
 local ts=math.sqrt(tx*tx+ty*ty+tz*tz)
 if C.BallSlipEpsilon<ts then
  local fi=math.min(ballFriction(ts)*ni,ts/7)
  local dx,dy,dz=tx/ts,ty/ts,tz/ts
  a.vx=a.vx-fi*dx a.vy=a.vy-fi*dy a.vz=a.vz-fi*dz
  b.vx=b.vx+fi*dx b.vy=b.vy+fi*dy b.vz=b.vz+fi*dz
  local si=fi*-2.5/R
  local wx=si*(ny*dz-nz*dy)
  local wy=si*(nz*dx-nx*dz)
  local wz=si*(nx*dy-ny*dx)
  a.wx=a.wx+wx a.wy=a.wy+wy a.wz=a.wz+wz
  b.wx=b.wx+wx b.wy=b.wy+wy b.wz=b.wz+wz
 end
 if aG then a.vz=0 end
 if bG then b.vz=0 end
 if not perch then return rn end
 local ivx,ivy=perch.vx,perch.vy
 perch.vx=ivx+psx perch.vy=ivy+psy
 if total<kinetic(a,R,g)+kinetic(b,R,g) then
  local lo,hi=0,1
  for _=1,20 do
   local al=(lo+hi)/2
   perch.vx=ivx+psx*al perch.vy=ivy+psy*al
   if total<kinetic(a,R,g)+kinetic(b,R,g) then hi=al else lo=al end
  end
  perch.vx=ivx+psx*lo perch.vy=ivy+psy*lo
 end
 return rn
end
local function resolveBalls(a,b,rest)
 if a.z>0 or a.vz>0 or b.z>0 or b.vz>0 then return resolveBalls3D(a,b,rest) end
 rest=rest or C.BallRestitution
 local ox,oy=b.x-a.x,b.y-a.y
 local d=math.sqrt(ox*ox+oy*oy)
 if d<1e-12 then return 0 end
 local nx,ny=ox/d,oy/d
 local rn=(a.vx-b.vx)*nx+(a.vy-b.vy)*ny
 if rn<=0 then return 0 end
 local ni=(1+rest)*rn/2
 a.vx=a.vx-ni*nx a.vy=a.vy-ni*ny
 b.vx=b.vx+ni*nx b.vy=b.vy+ni*ny
 local fx,fy=frictionImpulse(a.vx-b.vx,a.vy-b.vy,a.wx+b.wx,a.wy+b.wy,a.wz+b.wz,nx,ny,ni)
 if fx~=0 or fy~=0 then
  local R=C.R
  local ux,uy=-ny*fx,nx*fx
  a.vx=a.vx+ux a.vy=a.vy+uy b.vx=b.vx-ux b.vy=b.vy-uy
  local wx=2.5*ny*fy/R
  local wy=-2.5*nx*fy/R
  local wz=2.5*fx/R
  a.wx=a.wx+wx a.wy=a.wy+wy a.wz=a.wz+wz
  b.wx=b.wx+wx b.wy=b.wy+wy b.wz=b.wz+wz
 end
 return rn
end
local function capturePockets(state)
 local R,g=C.R,C.Gravity
 local minTip=math.rad(C.PocketTipMinDegrees)
 for _,b in ipairs(state.balls) do
  if not b.pocketed then
   if b.z>0 or b.vz>0 then
    if b.z<C.CushionHeight then
     local p=openingAt(state.geometry,b.x,b.y)
     if p then b.pocketed=true b.falling=true b.pocket=p.id b.wz=0 b.wx=0 b.wy=0 end
    end
   else
    local p=pocketAt(state.geometry,b.x,b.y)
    if p then
     b.pocketed=true b.falling=true b.pocket=p.id b.wz=0
     local ox,oy=b.x-p.x,b.y-p.y
     local d=math.sqrt(ox*ox+oy*oy)
     local depth=(p.radius-d)/R
     if d>1e-6 and depth<1 then
      local dx,dy=ox/d,oy/d
      local ix,iy=-dx,-dy
      local ta=math.max(math.asin(depth),minTip)
      local is=math.max(b.vx*ix+b.vy*iy,0)
      local as=is/(R*math.cos(ta))
      if R*as*as<g*math.cos(ta) then
       b.vx=b.vx-is*ix b.vy=b.vy-is*iy
       b.tip={px=p.x+dx*p.radius,py=p.y+dy*p.radius,nx=ix,ny=iy,theta=ta,omega=as}
      else b.wx=0 b.wy=0 end
     else b.wx=0 b.wy=0 end
    end
   end
  end
 end
end
local function goesOver(g,x,y,z,vx,vy)
 local R=C.R
 if not openingAt(g,x,y) then
  if not containsCenter(g,x,y,R) then return true end
  if z>=C.CushionHeight then
   for _,s in ipairs(g.segments) do
    local d=(x-s.ax)*s.nx+(y-s.ay)*s.ny
    if d<R and -R<d and vx*s.nx+vy*s.ny<0 then
     local sx,sy=s.bx-s.ax,s.by-s.ay
     local p=((x-s.ax)*sx+(y-s.ay)*sy)/(sx*sx+sy*sy)
     if p>=0 and p<=1 then return true end
    end
   end
   for _,p in ipairs(g.points) do
    local ox,oy=x-p.x,y-p.y
    local cr=R+p.radius
    if ox*ox+oy*oy<cr*cr and ox*vx+oy*vy<0 then return true end
   end
  end
 end
 return false
end
local function checkOffTable(state)
 for _,b in ipairs(state.balls) do
  if isAirborne(b) and goesOver(state.geometry,b.x,b.y,b.z,b.vx,b.vy) then leaveTable(b) end
 end
end
local function findEarliestHit(state,maxT,ignored,checkAir)
 local R=C.R
 local g=state.geometry
 local balls=state.balls
 local n=#balls
 local et,eh=maxT,nil
 for i=1,n do
  local a=balls[i]
  if not (a.pocketed or (ignored and ignored[a])) then
   local aAir=checkAir and isAirborne(a)
   local aMov=a.vx~=0 or a.vy~=0 or aAir
   local sr=math.sqrt(a.vx*a.vx+a.vy*a.vy)*maxT+R
   local near=math.abs(a.x)+sr>=g.halfLength or math.abs(a.y)+sr>=g.halfWidth
   if aMov and near and a.z<C.CushionHeight then
    for _,s in ipairs(g.segments) do
     local t=segmentTOI(a.x,a.y,a.vx,a.vy,R,s,et)
     if t and t<et then et=t eh={kind="rail",t=t,a=a,nx=s.nx,ny=s.ny,seg=s} end
    end
    for _,p in ipairs(g.points) do
     local t,nx,ny=pointTOI(a.x,a.y,a.vx,a.vy,R,p.x,p.y,p.radius,et)
     if t and t<et then et=t eh={kind="point",t=t,a=a,nx=nx,ny=ny} end
    end
   end
   for j=i+1,n do
    local b=balls[j]
    if not b.pocketed and not (ignored and ignored[b]) then
     local bAir=checkAir and isAirborne(b)
     local bMov=b.vx~=0 or b.vy~=0 or bAir
     if aMov or bMov then
      local t
      if aAir or bAir then t=sphereTOI(a.x,a.y,a.z,a.vx,a.vy,a.vz,b.x,b.y,b.z,b.vx,b.vy,b.vz,R,et)
      else t=circleTOI(a.x,a.y,a.vx,a.vy,b.x,b.y,b.vx,b.vy,R,et) end
      if t and t<et then et=t eh={kind="ball",t=t,a=a,b=b,nx=0,ny=0} end
     end
    end
   end
  end
 end
 return eh
end
local function pushOut(hit)
 local R,slop=C.R,C.ContactSlop
 local a=hit.a
 if hit.kind=="rail" and hit.seg then
  local s=hit.seg
  local d=(a.x-s.ax)*s.nx+(a.y-s.ay)*s.ny
  if d<R+slop then a.x=a.x+(R+slop-d)*s.nx a.y=a.y+(R+slop-d)*s.ny end
 elseif hit.kind=="ball" and hit.b and (isAirborne(a) or isAirborne(hit.b)) then
  local b=hit.b
  local ox,oy,oz=b.x-a.x,b.y-a.y,b.z-a.z
  local d=math.sqrt(ox*ox+oy*oy+oz*oz)
  local md=2*R+slop
  if d>1e-12 and d<md then
   local aA,bA=isAirborne(a),isAirborne(b)
   local nx,ny,nz=ox/d,oy/d,oz/d
   local share
   if not aA then share=0 elseif bA then share=0.5 else share=1 end
   local corr=md-d
   local function move(x,dir,sh)
    if sh<=0 then return end
    local pz=x.z
    x.x=x.x+dir*nx*corr*sh x.y=x.y+dir*ny*corr*sh
    x.z=math.max(0,x.z+dir*nz*corr*sh)
    local hc=x.z-pz
    if hc<=0 then return end
    local ke=0.5*(x.vx*x.vx+x.vy*x.vy+x.vz*x.vz)
    if ke>0 then
     local sc=math.sqrt(math.max(0,ke-C.Gravity*hc)/ke)
     x.vx=x.vx*sc x.vy=x.vy*sc x.vz=x.vz*sc
    end
   end
   move(a,-1,share)
   move(b,1,1-share)
  end
 elseif hit.kind=="ball" and hit.b then
  local b=hit.b
  local ox,oy=b.x-a.x,b.y-a.y
  local d=math.sqrt(ox*ox+oy*oy)
  local md=2*R+slop
  if d>1e-12 and d<md then
   local corr=(md-d)/2
   local nx,ny=ox/d,oy/d
   a.x=a.x-nx*corr a.y=a.y-ny*corr b.x=b.x+nx*corr b.y=b.y+ny*corr
  end
 end
end
local function layFlat(flyer,other,group)
 local R,g=C.R,C.Gravity
 local ox,oy,oz=other.x-flyer.x,other.y-flyer.y,other.z-flyer.z
 local hd=math.sqrt(ox*ox+oy*oy)
 local nx,ny=1,0
 if hd>1e-12 then nx=ox/hd ny=oy/hd end
 local md=2*R+C.ContactSlop
 if hd<md then flyer.x=flyer.x-nx*(md-hd) flyer.y=flyer.y-ny*(md-hd) end
 local ge=0
 for _,b in ipairs(group) do ge=ge+kinetic(b,R,g) end
 local vd=math.sqrt(math.max(4*R*R-oz*oz,1e-12))
 return {flyer=flyer,group=group,nx=nx,ny=ny,tilt=-oz/vd,vx=flyer.vx,vy=flyer.vy,energy=ge}
end
local function liftFlyer(f)
 local R,g=C.R,C.Gravity
 local fl=f.flyer
 local rs=(f.vx-fl.vx)*f.nx+(f.vy-fl.vy)*f.ny
 if rs<=0 then return end
 fl.vz=fl.vz+f.tilt*rs
 if fl.z<=0 and fl.vz<0 then fl.vz=0 end
 local ke,pe=0,0
 for _,b in ipairs(f.group) do
  local te=kinetic(b,R,g)
  local ve=0.5*b.vz*b.vz+g*b.z
  ke=ke+te-ve pe=pe+ve
 end
 if ke>0 and ke+pe>f.energy then
  local sc=math.sqrt(math.max(0,f.energy-pe)/ke)
  for _,b in ipairs(f.group) do b.vx=b.vx*sc b.vy=b.vy*sc b.wx=b.wx*sc b.wy=b.wy*sc b.wz=b.wz*sc end
 end
end
local function noteHit(state,a,b)
 if state.first then return end
 if a.id==0 then state.first=b.id state.contact={x=a.x,y=a.y}
 elseif b.id==0 then state.first=a.id state.contact={x=b.x,y=b.y} end
end
local advance
advance=function(state,dt,ignored,allowClusters)
 local instant={}
 local remaining=dt
 local count=0
 while remaining>1e-9 and count<C.MaxEventsPerStep do
  count=count+1
  local stepTime=remaining
  local checkAir=false
  for _,b in ipairs(state.balls) do
   if not b.pocketed and (b.z>0 or b.vz>0) then
    if not ignored or not ignored[b] then stepTime=math.min(remaining,C.AirStepSeconds) checkAir=true break end
   end
   stepTime=remaining
  end
  local hit=findEarliestHit(state,stepTime,ignored,checkAir)
  if hit then stepTime=hit.t end
  for _,b in ipairs(state.balls) do
   if not ignored or not ignored[b] then integrateBall(b,stepTime,state.geometry) end
  end
  state.time=state.time+stepTime
  local unused=remaining-stepTime
  capturePockets(state)
  if checkAir then checkOffTable(state) end
  if not hit or hit.a.pocketed or (hit.b and hit.b.pocketed) then
   remaining=unused
  else
   local b=hit.b
   local flyer=nil
   if b and isAirborne(hit.a)~=isAirborne(b) then
    if isAirborne(hit.a) then flyer=hit.a else flyer=b end
   end
   local cluster=nil
   if allowClusters and hit.kind=="ball" and b and (not isAirborne(hit.a) or not isAirborne(b)) then
    local same=flyer==nil
    local within=(not same) and math.abs(hit.a.z-b.z)<=C.SoftContactMaxHopInches
    if (same or within) and clusterTouches(state.balls,hit.a,b,ignored) then
     cluster=clusterGather(state.balls,hit.a,b,state.geometry,ignored,flyer)
    end
   end
   if cluster and b then
    local flat=nil
    if flyer then
     local other=b
     if flyer~=hit.a then other=hit.a end
     flat=layFlat(flyer,other,cluster)
    end
    local ox,oy=b.x-hit.a.x,b.y-hit.a.y
    local d=math.sqrt(ox*ox+oy*oy)
    local imp=0
    if d>1e-12 then imp=((hit.a.vx-b.vx)*ox+(hit.a.vy-b.vy)*oy)/d end
    if imp>0 then noteHit(state,hit.a,b) end
    local dur=resolveContacts(cluster,hit.a,b)
    if flat then liftFlyer(flat) end
    local ign={}
    for _,x in ipairs(cluster) do ign[x]=true end
    advance(state,dur,ign,false)
    unused=unused-dur
   else
    pushOut(hit)
    if hit.kind=="ball" and b then
     if resolveBalls(hit.a,b)>0 then noteHit(state,hit.a,b) end
    else
     local inc=-(hit.a.vx*hit.nx+hit.a.vy*hit.ny)
     resolveRail(hit.a,hit.nx,hit.ny,railRestitution(inc),C.RailFriction)
    end
   end
   remaining=unused
   if hit.t<=C.InstantHitSeconds then
    local c=(instant[hit.a] or 0)+1
    instant[hit.a]=c
    if C.MaxInstantHits<=c then stopBall(hit.a) if b then stopBall(b) end end
   end
   if C.MaxEventsPerStep<=count then stopBall(hit.a) if b then stopBall(b) end end
  end
 end
 return remaining
end
local function isAtRest(state)
 for _,b in ipairs(state.balls) do
  if isMoving(b) or (not b.pocketed and pocketAt(state.geometry,b.x,b.y)~=nil) then return false end
 end
 return true
end

local function firstContact(balls,ox,oy,dx,dy,excluded,pockets)
 local R=C.R
 local best,hitId=1e6,nil
 local found=false
 if pockets then
  for _,p in ipairs(GEO.pockets) do
   local t=pointTOI(ox,oy,dx,dy,0,p.x,p.y,p.radius,best)
   if t and t<best then best=t hitId=nil found=true end
  end
 end
 for _,b in ipairs(balls) do
  if b.id~=0 and b.id~=excluded then
   local t=circleTOI(ox,oy,dx,dy,b.x,b.y,0,0,R,best)
   if t and t<best then best=t hitId=b.id found=true end
  end
 end
 for _,s in ipairs(GEO.segments) do
  local t=segmentTOI(ox,oy,dx,dy,R,s,best)
  if t and t<best then best=t hitId=nil found=true end
 end
 for _,p in ipairs(GEO.points) do
  local t=pointTOI(ox,oy,dx,dy,R,p.x,p.y,p.radius,best)
  if t and t<best then best=t hitId=nil found=true end
 end
 if not found then return nil end
 return best,hitId
end

local function simulate(input,power,doYield,active)
 local balls,recs,byId={},{},{}
 local cue=nil
 for i,s in ipairs(input.balls) do
  local b=newBall(s.id,s.x,s.y)
  balls[i]=b
  if b.id==0 then cue=b end
 end
 if not cue then return nil end
 local state={time=0,geometry=GEO,balls=balls}
 strike(cue,{angle=input.angle,power=power,spin=input.spin,elevation=input.elevation})
 for i,b in ipairs(balls) do recs[i]={L={x=b.x,y=b.y},P={x=b.x,y=b.y},paths={},moved=false} end
 local contacted=false
 local maxSteps=math.floor(C.MaxShotSeconds/C.FixedStep)
 local steps,capped=0,false
 local sliceStart=doYield and tick() or 0
 while true do
  if isAtRest(state) then break end
  if steps>=maxSteps then capped=true break end
  advance(state,C.FixedStep,nil,true)
  steps=steps+1
  if state.first and not contacted then
   contacted=true
   for i,b in ipairs(balls) do
    if b==cue then
     local r=recs[i]
     local c=state.contact
     r.paths[#r.paths+1]={a=r.L,b={x=c.x,y=c.y},afterContact=false}
     r.L={x=c.x,y=c.y} r.P={x=c.x,y=c.y} r.moved=true
    end
   end
  end
  for i,b in ipairs(balls) do
   local r=recs[i]
   local cx,cy=b.x,b.y
   local mx,my=cx-r.P.x,cy-r.P.y
   local m2=mx*mx+my*my
   if m2>1e-10 then
    r.moved=true
    local lx,ly=r.P.x-r.L.x,r.P.y-r.L.y
    local l2=lx*lx+ly*ly
    if l2>0.0025 then
     local cr=lx*my-ly*mx
     local dt=lx*mx+ly*my
     if dt<=0 or math.abs(cr)>0.02*math.sqrt(l2*m2) then
      r.paths[#r.paths+1]={a=r.L,b={x=r.P.x,y=r.P.y},afterContact=state.first~=nil}
      r.L={x=r.P.x,y=r.P.y}
     end
    end
    r.P={x=cx,y=cy}
   end
  end
  if doYield and steps%4==0 and (tick()-sliceStart>SIM_SLICE or tick()<(H.menuUntil or 0)) then
   repeat
    task.wait()
    if not H.Running or (active and not active()) then return nil end
   until tick()>=(H.menuUntil or 0)
   sliceStart=tick()
   if not H.Running or not H.CurrentInput or H.CurrentInput.ballsKey~=input.ballsKey then return nil end
  end
 end
 local out={balls={},byId={},settled=not capped,firstContact=state.first,contact=state.contact,steps=steps,duration=state.time}
 for i,b in ipairs(balls) do
  local r=recs[i]
  local dx,dy=r.P.x-r.L.x,r.P.y-r.L.y
  if dx*dx+dy*dy>0.0004 then r.paths[#r.paths+1]={a=r.L,b={x=r.P.x,y=r.P.y},afterContact=state.first~=nil} end
  local o={id=b.id,p={x=b.x,y=b.y},r=C.R,pocketed=b.pocketed,pocket=b.pocket,offTable=b.offTable,moved=r.moved,paths=r.paths}
  out.balls[#out.balls+1]=o
  out.byId[b.id]=o
 end
 return out
end
H.Simulate=simulate
H.FirstContact=firstContact
local PHYSICS_END=true

local RS=game:GetService("RunService")
local UIS=game:GetService("UserInputService")
local Players=game:GetService("Players")
local function finite(n) return type(n)=="number" and n==n and n>-1e7 and n<1e7 end
local function V(x,y) return {x=x,y=y} end
local function add(a,b) return V(a.x+b.x,a.y+b.y) end
local function mul(a,s) return V(a.x*s,a.y*s) end

local function lowestBall(balls)
 local lowest=nil
 for _,b in ipairs(balls) do
  if not b.pocketed and b.id>=1 and b.id<=15 and (not lowest or b.id<lowest) then lowest=b.id end
 end
 return lowest
end
local function eightIsReady(balls,group)
 if group~="Solid" and group~="Stripe" then
  local solids,stripes=0,0
  for _,b in ipairs(balls) do
   if not b.pocketed then
    if b.id>=1 and b.id<=7 then solids=solids+1 elseif b.id>=9 and b.id<=15 then stripes=stripes+1 end
   end
  end
  return solids==0 or stripes==0
 end
 for _,b in ipairs(balls) do
  if not b.pocketed and ((group=="Solid" and b.id>=1 and b.id<=7) or (group=="Stripe" and b.id>=9 and b.id<=15)) then return false end
 end
 return true
end
local function showBallPreview(ball,primary,extras,ready)
 return ball.moved and (ball.id==0 or ball.id==primary or extras or (ball.id==8 and ready==false))
end
local function ballSide(id,group,ready)
 if group=="NineBall" then return id and id>=1 and id<=15 and "Own" or nil end
 if group~="Solid" and group~="Stripe" then return nil end
 if id==8 then return ready and "Own" or nil end
 if id==0 or not id or id<1 or id>15 then return nil end
 local own=(group=="Solid" and id<=7) or (group=="Stripe" and id>=9)
 return own and "Own" or "Opponent"
end
-- Direct shot advisor. Coordinates are table inches. No input is sent.
local Coach={enabled=true,banks=true,epoch=0,mode="Auto",manualTurn="Auto",width=2}
function Coach.reset()
 H.Group="Unknown"
 Coach.autoGroup=nil Coach.turn=nil Coach.detected=nil
 Coach.epoch=Coach.epoch+1 Coach.done=nil Coach.pick=nil
end
-- Only use explicit local-player labels. Never infer ownership from remaining balls.
function Coach.parse(labels)
 local group,turn,mode
 for _,t in ipairs(labels) do
  t=t:lower():gsub("<[^>]+>",""):gsub("%s+"," "):gsub("^ ",""):gsub(" $","")
  local side=t:match("^you are:? (.+)$") or t:match("^your team:? (.+)$") or t:match("^your balls:? (.+)$")
  if side=="solids" or side=="solid" then group="Solid" end
  if side=="stripes" or side=="stripe" then group="Stripe" end
  if t:find("opponent",1,true) and t:find("turn",1,true) or t:find("teammate",1,true) and t:find("turn",1,true) then turn="Wait"
  elseif t:find("your turn",1,true) and turn~="Wait" then turn="Play" end
  local a,b=t:match("^([123])%s*v[s]?%s*([123])$")
  if a and a==b then mode=a.."v"..b end
 end
 return group,turn,mode
end
function Coach.scan(hud)
 if not hud or (hud:IsA("ScreenGui") and hud.Enabled==false) then return end
 local labels={}
 for _,o in ipairs(hud:GetDescendants()) do
  if o:IsA("TextLabel") or o:IsA("TextButton") then
   local visible=true
   local n=o
   while n and n~=hud do
    if n:IsA("GuiObject") and n.Visible==false then visible=false break end
    n=n.Parent
   end
   if visible then labels[#labels+1]=o.Text end
  end
 end
 return Coach.parse(labels)
end
function Coach.rank(input,group,bank)
 local balls=input.balls
 local cue,options=nil,{}
 local ready=eightIsReady(balls,group)
 for _,b in ipairs(balls) do if b.id==0 then cue=b end end
 if not cue or (group~="Solid" and group~="Stripe") then return options end
 local D=2*C.R
 local function clear(a,b,id)
  local x,y=b.x-a.x,b.y-a.y
  local dd=x*x+y*y
  if dd<0.00001 then return false end
  for _,o in ipairs(balls) do
   if o.id~=0 and o.id~=id and not o.pocketed then
    local u,v=o.x-a.x,o.y-a.y
    local t=clamp((u*x+v*y)/dd,0,1)
    if (u-t*x)^2+(v-t*y)^2<(D+0.025)^2 then return false end
   end
  end
  return true
 end
 for _,b in ipairs(balls) do
  if not b.pocketed and ballSide(b.id,group,ready)=="Own" then
   for _,p in ipairs(GEO.pockets) do
    for rail=bank and 1 or 0,bank and 4 or 0 do
    local dest=p
    if bank then
     local vert=rail<=2
     local wall=(rail%2==1 and 1 or -1)*((vert and GEO.halfLength or GEO.halfWidth)-C.R)
     local z=vert and b.x or b.y
     local q=vert and p.x or p.y
     local denom=2*wall-q-z
     local t=math.abs(denom)>0.001 and (wall-z)/denom or -1
     dest=nil
     if t>0 and t<1 then
      local k=vert and (b.y+t*(p.y-b.y)) or (b.x+t*(p.x-b.x))
      if math.abs(k)<(vert and GEO.halfWidth or GEO.halfLength)-4 and (vert or math.abs(k)>3.5) then
       dest=vert and V(wall,k) or V(k,wall)
      end
     end
    end
    if dest and (not bank or clear(dest,p,b.id)) then
    local x,y=dest.x-b.x,dest.y-b.y
    local d=math.sqrt(x*x+y*y)
    if d>0.01 then
     x,y=x/d,y/d
     local g=V(b.x-D*x,b.y-D*y)
     local u,v=g.x-cue.x,g.y-cue.y
     local a=math.sqrt(u*u+v*v)
     local dot=a>0.01 and (u*x+v*y)/a or 0
     if dot>0.32 and containsCenter(GEO,g.x,g.y,-C.R)
       and clear(cue,g,b.id) and clear(b,dest,b.id) then
      options[#options+1]={id=b.id,ball=b,cue=cue,pocket=p,ghost=g,angle=atan2(v,u),
       via=bank and dest or nil,cost=0.6*a+d+math.sqrt((dest.x-p.x)^2+(dest.y-p.y)^2)+95*(1-dot),cut=math.deg(math.acos(clamp(dot,0,1)))}
     end
    end
   end
  end
 end
 end end
 table.sort(options,function(a,b) return a.cost<b.cost end)
 return options
end
function Coach.valid(out,c)
 if not out or not out.settled or out.firstContact~=c.id then return false end
 local t,w=out.byId[c.id],out.byId[0]
 if not w or w.pocketed or not t or not t.pocketed or t.pocket~=c.pocket.id then return false end
 for _,o in ipairs(out.balls) do
  if o.offTable or (o.id~=c.id and o.pocketed) then return false end
 end
 return true
end
function Coach.choose(input,group,active)
 for pass=1,Coach.banks and 2 or 1 do
 local list=Coach.rank(input,group,pass==2)
 local started=tick()
 local best,cost=nil,math.huge
 for i=1,math.min(#list,6) do
  local c=list[i]
  if c.cost>=cost then break end
  for _,power in ipairs({0.30,0.45,0.60,0.75}) do
   if tick()-started>=SIM_SLICE or tick()<(H.menuUntil or 0) then
    repeat
     task.wait()
     if not active() then return nil end
    until tick()>=(H.menuUntil or 0)
    started=tick()
   end
   if not active() then return nil end
   local out=simulate({balls=input.balls,ballsKey=input.ballsKey,angle=c.angle,
    spin=V(0,0),elevation=C.CueElevation},power,true,active)
   if Coach.valid(out,c) then
    local score=c.cost+power*15
    if score<cost then cost=score best=c best.power=power end
    break
   end
  end
 end
 if best then return best end
 end
 return nil
end
local function safePocket(result,id,group,ready,lowest)
 local ball=result.byId[id]
 local white=result.byId[0]
 local eight=result.byId[8]
 if group=="NineBall" then
  return ball~=nil and ball.pocketed and result.settled and lowest~=nil and result.firstContact==lowest and not (white and white.pocketed)
 end
 return ball~=nil and ball.pocketed and result.settled and ballSide(id,group,ready)=="Own"
  and ballSide(result.firstContact,group,ready)=="Own"
  and not (white and white.pocketed) and not (eight and eight.pocketed and not ready)
end

local yellow=Color3.fromRGB(255,220,30)
local cyan=Color3.fromRGB(90,220,255)
local whiteColor=Color3.fromRGB(245,245,245)
local red=Color3.fromRGB(255,70,70)
local green=Color3.fromRGB(90,245,130)
local pink=Color3.fromRGB(255,105,180)
local neutral=Color3.fromRGB(190,190,190)
local function pathColor(id,group,ready)
 if id==0 then return whiteColor end
 if group=="NineBall" then return id==9 and green or pink end
 if id==8 then return ready and green or red end
 if group~="Solid" and group~="Stripe" then return neutral end
 local own=(group=="Solid" and id>=1 and id<=7) or (group=="Stripe" and id>=9 and id<=15)
 return own and pink or cyan
end
local function markerColor(ball,primary,group,ready,extras)
 if ball.id==0 then return ball.pocketed and red or whiteColor end
 if ball.id==8 then return pathColor(8,group,ready) end
 local side=ballSide(ball.id,group,ready)
 if side=="Opponent" and ball.pocketed then return red end
 if ball.id==primary then return yellow end
 if extras and side=="Own" then return pink end
 if extras and side=="Opponent" then return cyan end
 if not side then return neutral end
 return ball.pocketed and green or cyan
end

local lines,extraLines,markers,connections={},{},{},{}
for i=1,64 do
 local l=Drawing.new("Line")
 l.Color=yellow l.Thickness=2 l.Visible=false l.ZIndex=90 lines[i]=l
end
for i=1,128 do
 local l=Drawing.new("Line")
 l.Color=cyan l.Thickness=1.5 l.Visible=false l.ZIndex=89 extraLines[i]=l
end
for id=0,15 do
 local c=Drawing.new("Circle")
 c.Color=id==0 and whiteColor or cyan c.Thickness=2 c.NumSides=40
 c.Filled=id~=0 c.Transparency=id==0 and 0 or 0.35 c.Visible=false c.ZIndex=91
 markers[id+1]=c
end
local ghost=Drawing.new("Circle")
ghost.Color=yellow ghost.Thickness=2 ghost.NumSides=40 ghost.Filled=false ghost.Visible=false ghost.ZIndex=91
local function newBadge(color)
 local ring=Drawing.new("Circle")
 ring.Color=color ring.Thickness=2 ring.NumSides=40 ring.Filled=false ring.Visible=false ring.ZIndex=93
 local text=Drawing.new("Text")
 text.Color=color text.Size=15 text.Font=1 text.Outline=true text.Center=true text.Visible=false text.ZIndex=94
 return {ring=ring,text=text}
end
local warningDrawings={eight=newBadge(red),white=newBadge(red)}
local pocketDrawings={}
for id=1,15 do pocketDrawings[id]=newBadge(green) end

local shown,wasShown={},{}
local function show(d) d.Visible=true shown[d]=true end
local function endFrame()
 for d in pairs(wasShown) do if not shown[d] then d.Visible=false end end
 wasShown=shown shown={}
end
local function hideAll()
 for d in pairs(wasShown) do pcall(function() d.Visible=false end) end
 for d in pairs(shown) do pcall(function() d.Visible=false end) end
 shown={} wasShown={}
end
local function remove(d) pcall(function() d:Remove() end) end
function H.Stop()
 if not H.Running then return end
 H.Running=false
 for _,c in ipairs(connections) do pcall(function() c:Disconnect() end) end
 for _,l in ipairs(lines) do remove(l) end
 for _,l in ipairs(extraLines) do remove(l) end
 for _,c in ipairs(markers) do remove(c) end
 remove(ghost)
 if Coach.ui and not Coach.ui.Unloaded then pcall(function() Coach.ui:Destroy() end) end
 remove(Coach.bankLine) remove(Coach.line) remove(Coach.ring) remove(Coach.badge.ring) remove(Coach.badge.text)
 for _,w in pairs(warningDrawings) do remove(w.ring) remove(w.text) end
 for _,w in pairs(pocketDrawings) do remove(w.ring) remove(w.text) end
end

local F={ok=false,cx=0,cz=0,rx=1,rz=0,lx=0,lz=-1,planeY=3.094,vw=1920,vh=1080}
local bound={}
local function isPart(i) local c=i.ClassName return c=="MeshPart" or c=="Part" end
local function mirrorY() return MIRROR and -1 or 1 end
local function toGame(p)
 local dx,dz=p.X-F.cx,p.Z-F.cz
 return (dx*F.rx+dz*F.rz)/STUDS_PER_INCH,(dx*F.lx+dz*F.lz)/STUDS_PER_INCH*mirrorY()
end
local function world(x,y)
 local s=STUDS_PER_INCH
 local yy=y*mirrorY()
 return Vector3.new(F.cx+(F.rx*x+F.lx*yy)*s,F.planeY,F.cz+(F.rz*x+F.lz*yy)*s)
end
local function findGuiNumber(root)
 if not root then return nil end
 local list={root}
 for _,d in ipairs(root:GetDescendants()) do list[#list+1]=d end
 local fallback=nil
 for _,d in ipairs(list) do
  local ok,t=pcall(function() return d.Text end)
  if ok and type(t)=="string" and t:match("%d") then
   if t:match("%%") then return d end
   fallback=fallback or d
  end
 end
 return fallback
end
local function findNamed(root,pattern)
 if not root then return nil end
 for _,d in ipairs(root:GetDescendants()) do
  if d.Name:lower():find(pattern) then return d end
 end
 return nil
end
local function bindScene()
 local cv=workspace:FindFirstChild("ClientVisuals")
 local holder=cv and cv:FindFirstChild("Balls")
 local set,setD=nil,INF
 local cam=workspace.CurrentCamera
 local cp=cam and cam.CFrame and cam.CFrame.Position
 if holder then
  for _,f in ipairs(holder:GetChildren()) do
   local cb=f:FindFirstChild("CueBall")
   local p=cb and cb.Position
   if p then
    local d=0
    if cp then d=(p.X-cp.X)^2+(p.Y-cp.Y)^2+(p.Z-cp.Z)^2 end
    if d<setD then set=f setD=d end
   end
  end
 end
 bound.set=set
 local parts={}
 if set then
  for _,c in ipairs(set:GetChildren()) do
   local id=nil
   if c.Name=="CueBall" then id=0 else id=tonumber(c.Name:match("^Ball(%d+)$")) end
   if id and id<=15 then parts[#parts+1]={id=id,part=c} end
  end
 end
 bound.balls=parts
 local suffix=set and set.Name:match("_(%d+)$")
 local tables=workspace:FindFirstChild("Tables")
 local tbl=tables and suffix and tables:FindFirstChild("Table_"..suffix)
 local cloth=tbl and tbl:FindFirstChild("Cloth")
 if cloth then
  local p=cloth.Position
  local cf=cloth.CFrame
  if p then
   F.cx,F.cz=p.X,p.Z
   local r=cf and cf.RightVector
   local l=cf and cf.LookVector
   if r and l and finite(r.X) and finite(l.X) then
    local rl=math.sqrt(r.X*r.X+r.Z*r.Z)
    local ll=math.sqrt(l.X*l.X+l.Z*l.Z)
    if rl>0.5 and ll>0.5 then F.rx,F.rz,F.lx,F.lz=r.X/rl,r.Z/rl,l.X/ll,l.Z/ll end
   end
   F.ok=true
  end
 else F.ok=false end
 H.Stats.table=tbl and tbl.Name or "missing"
 local gl=cv and cv:FindFirstChild("Guideline")
 local pts={}
 if gl then
  for _,d in ipairs(gl:GetDescendants()) do
   if d.ClassName=="Attachment" or isPart(d) then pts[#pts+1]=d end
  end
 end
 bound.guidePoints=pts
 local stick=cv and cv:FindFirstChild("CueStick")
 local addr=stick and stick.Address
 if addr~=bound.stickAddress or tick()-(bound.stickTime or 0)>2 then
  bound.stickAddress=addr bound.stickTime=tick()
  local best,size,alt,asz=nil,0,nil,0
  if stick then
   for _,d in ipairs(stick:GetDescendants()) do
    if isPart(d) then
     local s=d.Size
     if s then
      local m=math.max(s.X,s.Y,s.Z)
      local mid=s.X+s.Y+s.Z-m-math.min(s.X,s.Y,s.Z)
      local ok,t=pcall(function() return d.Transparency end)
      local vis=not (ok and finite(t) and t>0.99)
      if m>asz then alt=d asz=m end
      if vis and m>=5*math.max(mid,0.01) and m>size then best=d size=m end
     end
    end
   end
  end
  bound.cuePart=best or alt
 end
 local lp=Players.LocalPlayer
 local pg=lp and lp:FindFirstChild("PlayerGui")
 local hud=pg and pg:FindFirstChild("PoolHud")
 bound.hud=hud
 local tableName=set and set.Name
 if tableName and Coach.tableName and tableName~=Coach.tableName then Coach.reset() Coach.count=nil end
 if tableName then Coach.tableName=tableName end
 local ok,g,t,m=pcall(Coach.scan,hud)
 Coach.turn=ok and t or nil
 if ok and g then Coach.autoGroup=g end
 if ok and m then Coach.detected=m end
 local selector=hud and hud:FindFirstChild("SpinSelector")
 local toggle=selector and selector:FindFirstChild("SpinToggle")
 bound.elevation=toggle and toggle:FindFirstChild("CueAngle")
 local dot=findNamed(toggle,"dot") or findNamed(selector,"dot")
 if not dot then
  local function scan(root)
   if not root then return nil end
   for _,d in ipairs(root:GetDescendants()) do
    local ok,good=pcall(function()
     local ds,ps=d.AbsoluteSize,d.Parent.AbsoluteSize
     return ds.X>2 and math.abs(ds.X-ds.Y)<2 and math.abs(ps.X-ps.Y)<2 and ps.X>ds.X*2.5 and ps.X<ds.X*14
    end)
    if ok and good then return d end
   end
   return nil
  end
  dot=scan(toggle) or scan(selector)
 end
 bound.spinDot=dot
 bound.spinBall=dot and dot.Parent
 local bar=hud and hud:FindFirstChild("PowerBar")
 bound.powerBar=bar
 bound.powerLabel=findGuiNumber(bar)
 bound.powerFill=findNamed(bar,"fill")
end
H.Bind=bindScene
task.spawn(function()
 while H.Running do
  local ok,err=pcall(bindScene)
  H.Stats.bindError=not ok and tostring(err) or nil
  task.wait(0.4)
 end
end)

local function readPower(gap)
 local l=bound.powerLabel
 if l then
  local ok,t=pcall(function() return l.Text end)
  local n=ok and type(t)=="string" and tonumber(t:match("([%d%.]+)")) or nil
  if n and finite(n) then
   if t:find("%",1,true) or n>1.0001 then n=n/100 end
   if n>=0 and n<=1 then
    H.Stats.powerSource="label" return n
   end
  end
 end
 local f=bound.powerFill
 if f then
  local ok,s=pcall(function() return f.Size end)
  if ok and s then
   local v=math.max(s.X.Scale,s.Y.Scale)
   if finite(v) and v>=0 and v<=1.0001 then H.Stats.powerSource="fill" return clamp(v,0,1) end
  end
 end
 if gap and finite(gap) then
  local v=(gap-2.5*STUDS_PER_INCH)/1.3
  if v>-0.1 and v<1.15 then H.Stats.powerSource="pullback" return clamp(v,0,1) end
 end
 H.Stats.powerSource="unknown"
 return nil
end
local function readElevation()
 local l=bound.elevation
 local ok,t=pcall(function() return l.Text end)
 local n=ok and type(t)=="string" and tonumber(t:match("([%d%.]+)")) or nil
 if n and finite(n) then return clamp(n,C.CueElevation,C.MaxElevation) end
 return C.CueElevation
end
local function readSpin()
 local ok,res=pcall(function()
  local hud=bound.hud
  local sel=hud and hud:FindFirstChild("SpinSelector")
  local tg=sel and sel:FindFirstChild("SpinToggle")
  local bb=tg and tg:FindFirstChild("CueBall")
  local d=bb and bb:FindFirstChild("StrikePoint")
  if not bb or not d then return nil end
  local bp,dp=bb.AbsolutePosition,d.AbsolutePosition
  local size=64
  local badge=tg:FindFirstChild("CueAngle")
  if badge then
   local v=badge.AbsolutePosition.Y-6-bp.Y
   if finite(v) and v>=30 and v<=100 then size=v end
  end
  local c=size/2-7
  if not (finite(bp.X) and finite(dp.X) and finite(bp.Y) and finite(dp.Y)) then return nil end
  local nx=(dp.X-bp.X)/c-1
  local ny=1-(dp.Y-bp.Y)/c
  if math.abs(nx)<0.03 then nx=0 end
  if math.abs(ny)<0.03 then ny=0 end
  return V(clamp(nx,-1,1)*C.MaxSpinOffset,clamp(ny,-1,1)*C.MaxSpinOffset)
 end)
 if ok and res then H.Stats.spinSource="dot" return res end
 H.Stats.spinSource=ok and "missing" or "unreadable"
 return V(0,0)
end
local function readAim(cue)
 local part=bound.cuePart
 if not part then return nil,"no cue stick" end
 local ok,res,why=pcall(function()
  local t=part.Transparency
  local s,cf,p=part.Size,part.CFrame,part.Position
  if not s or not cf or not p then return nil,"cue unreadable" end
  local axis
  if s.X>=s.Y and s.X>=s.Z then axis=cf.RightVector elseif s.Y>=s.Z then axis=cf.UpVector else axis=cf.LookVector end
  local ax=(axis.X*F.rx+axis.Z*F.rz)
  local ay=(axis.X*F.lx+axis.Z*F.lz)*mirrorY()
  local al=math.sqrt(ax*ax+ay*ay)
  if al<0.3 then return nil,"cue vertical" end
  ax,ay=ax/al,ay/al
  local px,py=toGame(p)
  local flip=(cue.x-px)*ax+(cue.y-py)*ay<0
  if flip then ax,ay=-ax,-ay end
  local len=math.max(s.X,s.Y,s.Z)
  local gap=nil
  if len>5.5 and len<8.5 then
   local k=flip and -1 or 1
   local tx,ty,tz=p.X+axis.X*k*len/2,p.Y+axis.Y*k*len/2,p.Z+axis.Z*k*len/2
   local cw=world(cue.x,cue.y)
   local d=math.sqrt((tx-cw.X)^2+(ty-cw.Y)^2+(tz-cw.Z)^2)
   gap=d-1.215*STUDS_PER_INCH
  end
  return V(ax,ay),gap
 end)
 if not ok then return nil,tostring(res) end
 return res,why
end

local function refineAim(cue,dir,balls)
 local pts=bound.guidePoints
 if not pts or #pts==0 then return dir,"cue" end
 local reach=firstContact(balls,cue.x,cue.y,dir.x,dir.y)
 local maxF=(reach or 100)+2.5
 local bx,by,bf=nil,nil,0
 for _,inst in ipairs(pts) do
  local ok,p=pcall(function()
   if inst.ClassName=="Attachment" then return inst.WorldPosition end
   local t=inst.Transparency
   if finite(t) and t>0.99 then return nil end
   return inst.Position
  end)
  if ok and p and finite(p.X) and finite(p.Z) then
   local x,y=toGame(p)
   local rx,ry=x-cue.x,y-cue.y
   local f=rx*dir.x+ry*dir.y
   local lat=math.abs(rx*dir.y-ry*dir.x)
   if f>3 and f<=maxF and lat<0.6 and f>bf then bx,by,bf=rx,ry,f end
  end
 end
 if bx then
  local l=math.sqrt(bx*bx+by*by)
  return V(bx/l,by/l),"guide"
 end
 return dir,"cue"
end
local currentBalls={}
local latest,preview,guideCache=nil,nil,nil
local previous={}
local quietAt=0
local ownGroup="Unknown"
local function resolveGroup(balls)
 if #balls>=15 and Coach.count and Coach.count<=12 then Coach.reset() end
 if #balls>0 then Coach.count=#balls end
 if H.Group=="Unknown" then return Coach.autoGroup or "Unknown" end
 return H.Group
end
local function snapshot()
 local st=H.Stats
 latest=nil
 st.previewStatus="Waiting for pool table"
 if not H.Enabled then currentBalls={} return end
 local cam=workspace.CurrentCamera
 local vp=cam and cam.ViewportSize
 F.vw=vp and finite(vp.X) and vp.X>0 and vp.X or 1920
 F.vh=vp and finite(vp.Y) and vp.Y>0 and vp.Y or 1080
 if not F.ok or not bound.balls or #bound.balls==0 then H.Waiting=true currentBalls={} return end
 local raw,ys={},{}
 for _,e in ipairs(bound.balls) do
  local part=e.part
  local ok,p,t=pcall(function() return part.Position,part.Transparency end)
  if ok and p and finite(p.X) and finite(p.Y) and finite(p.Z) and not (finite(t) and t>0.99) then
   local x,y=toGame(p)
   raw[#raw+1]={id=e.id,x=x,y=y,wy=p.Y}
   ys[#ys+1]=p.Y
  end
 end
 if #raw==0 then H.Waiting=true currentBalls={} st.previewStatus="No balls" return end
 table.sort(ys)
 local plane=ys[math.floor((#ys+1)/2)]
 F.planeY=plane
 local balls={}
 for _,b in ipairs(raw) do
  if math.abs(b.wy-plane)<0.15 and containsCenter(GEO,b.x,b.y,0) and not pocketAt(GEO,b.x,b.y) then
   balls[#balls+1]={id=b.id,x=b.x,y=b.y,p=V(b.x,b.y),r=C.R}
  end
 end
 table.sort(balls,function(a,b) return a.id<b.id end)
 H.Waiting=false
 currentBalls=balls
 ownGroup=resolveGroup(balls)
 if Coach.manualTurn=="Wait" or (Coach.manualTurn=="Auto" and Coach.turn=="Wait") then
  st.previewStatus="Waiting for your turn" return
 end
 st.ballCount=#balls
 local white,moved=nil,false
 for _,b in ipairs(balls) do
  if b.id==0 then white=b end
  local last=previous[b.id]
  if last and ((b.x-last.x)^2+(b.y-last.y)^2)>0.0025 then moved=true end
  previous[b.id]=V(b.x,b.y)
 end
 if moved then quietAt=tick()+0.18 end
 if not white then st.previewStatus="Cue ball not on table" return end
 if tick()<quietAt then st.previewStatus="Balls moving" return end
 local dir,why=readAim(white)
 if not dir then st.previewStatus="Aim: "..tostring(why or "unavailable") return end
 local power=readPower(why)
 st.powerPercent=power and math.floor(power*100+0.5) or nil
 local canSimulate=power and power>=C.MinPowerToShoot
 if canSimulate then
  power=clamp(math.floor(power*100+0.5)/100,C.MinPowerToShoot,1)
  st.powerMode="live"
 else
  st.powerMode=power and "below minimum" or "unavailable"
  power=0 -- sentinel for geometry only
 end
 local spin=readSpin()
 local sx,sy=clampSpin(spin.x,spin.y)
 spin=V(sx*mirrorY(),sy)
 local elevation=readElevation()
 st.spinX=sx st.spinY=sy st.elevation=elevation
 dir,st.aimSource=refineAim(white,dir,balls)
 local angle=atan2(dir.y,dir.x)
 local parts={tostring(bound.set and bound.set.Name)}
 for _,b in ipairs(balls) do parts[#parts+1]=string.format("%d:%.3f,%.3f",b.id,b.x,b.y) end
 local ballsKey=table.concat(parts,"|")
 local shotKey=string.format("%.3f,%.3f:%.1f:%.2f",spin.x,spin.y,elevation,power)
 local base=ballsKey.."|"..shotKey.."|"..string.format("%.6f",angle)
 latest={balls=balls,angle=angle,dir=dir,spin=spin,elevation=elevation,power=power,ballsKey=ballsKey,shotKey=shotKey,base=base,key=base}
 st.previewStatus="Computing preview"
end

task.spawn(function()
 while H.Running do
  local input=latest
  if H.Enabled and input and tick()>=H.menuUntil and input.power>=C.MinPowerToShoot and (not preview or preview.key~=input.key) then
   local start=tick()
   local ok,err=pcall(function()
    local function current()
     return H.Enabled and latest and latest.key==input.key
    end
    local actual=simulate(input,input.power,true,current)
    if actual and H.Running and current() then
     preview={key=input.key,base=input.base,ballsKey=input.ballsKey,shotKey=input.shotKey,angle=input.angle,guide=actual,actual=actual}
     H.Stats.computeMs=math.floor((tick()-start)*1000)
     H.Stats.simSteps=actual.steps
     H.Stats.settled=actual.settled
     H.Stats.target=actual.firstContact
    end
   end)
   H.Stats.simulationError=not ok and tostring(err) or nil

  end
  task.wait(0.015)
 end
end)

local function sanePoint(x,y)
 return finite(x) and finite(y) and x>-F.vw and x<F.vw*2 and y>-F.vh and y<F.vh*2
end
local function toScreen(p)
 local s,visible=WorldToScreen(world(p.x,p.y))
 if visible and s and sanePoint(s.X,s.Y) then return s.X,s.Y end
 return nil
end
local function drawLine(line,seg,color)
 local ax,ay=toScreen(seg.a)
 if not ax then return false end
 local bx,by=toScreen(seg.b)
 if not bx then return false end
 line.Color=color line.From=Vector2.new(ax,ay) line.To=Vector2.new(bx,by) show(line)
 return true
end
local function project(ball)
 local x,y=toScreen(ball.p)
 if not x then return nil end
 local qx,qy=toScreen(add(ball.p,V(ball.r,0)))
 if not qx then return nil end
 local radius=math.sqrt((qx-x)^2+(qy-y)^2)
 if not finite(radius) then return nil end
 return Vector2.new(x,y),clamp(radius,1,400)
end
local function drawCircle(circle,ball,color)
 local p,radius=project(ball)
 if not p then return false end
 circle.Position=p circle.Radius=math.max(3,radius) circle.Color=color show(circle)
 return true
end
local function drawBadge(drawing,ball,message,color)
 local p,radius=project(ball)
 if not p then return false end
 radius=math.max(5,radius+3)
 if color then drawing.ring.Color=color drawing.text.Color=color end
 drawing.ring.Position=p drawing.ring.Radius=radius show(drawing.ring)
 drawing.text.Position=Vector2.new(p.X,p.Y-radius-20)
 drawing.text.Text=message show(drawing.text)
 return true
end

Coach.bankLine=Drawing.new("Line")
Coach.bankLine.ZIndex=88 Coach.bankLine.Visible=false
Coach.line=Drawing.new("Line")
Coach.line.Thickness=2 Coach.line.ZIndex=88 Coach.line.Visible=false
Coach.ring=Drawing.new("Circle")
Coach.ring.Thickness=2 Coach.ring.NumSides=40 Coach.ring.Filled=false
Coach.ring.ZIndex=93 Coach.ring.Visible=false
Coach.badge=newBadge(green)
function Coach.key()
 if Coach.enabled and H.Running and H.Enabled and latest and (ownGroup=="Solid" or ownGroup=="Stripe") then
  return latest.ballsKey.."|"..ownGroup.."|"..Coach.epoch
 end
end
task.spawn(function()
 while H.Running do
  local k=Coach.key()
  if not k then Coach.done=nil Coach.pick=nil
  elseif k~=Coach.done and tick()>=H.menuUntil then
   local function active() return k==Coach.key() end
   local ok,pick=pcall(Coach.choose,latest,ownGroup,active)
   if active() then
    Coach.done=k Coach.pick=ok and pick or nil
    Coach.failed=not ok
    if not ok then H.Stats.advisorError=tostring(pick) end
   end
  end
  task.wait(0.10)
 end
end)
function Coach.draw()
 if not Coach.enabled or not H.Enabled or not latest then return "" end
 local k=Coach.key()
 if not k then return "H: select your team's solids or stripes | " end
 if k~=Coach.done then return "Checking shots... | " end
 if Coach.failed then return "Advisor unavailable | " end
 local c=Coach.pick
 if not c then return "No clean pot found in tested shots | " end
 Coach.line.Thickness=Coach.width Coach.bankLine.Thickness=Coach.width
 drawLine(Coach.line,{a=c.ball,b=c.via or c.pocket},green)
 if c.via then drawLine(Coach.bankLine,{a=c.via,b=c.pocket},green) end
 drawCircle(Coach.ring,{p=c.ghost,r=C.R},cyan)
 drawBadge(Coach.badge,{p=c.pocket,r=C.R},"POT",green)
 return (c.via and "BANK | " or "DIRECT | ")..string.format("Try #%d > POT | %.0f%% power, center spin, %.0f deg elevation | %.0f deg cut | ",c.id,c.power*100,C.CueElevation,c.cut)
end
local KEY_X,KEY_O,KEY_SPACE,KEY_F7,KEY_G=Enum.KeyCode.X.Value,Enum.KeyCode.O.Value,Enum.KeyCode.Space.Value,Enum.KeyCode.F7.Value,Enum.KeyCode.H.Value
local GROUPS={"Unknown","Solid","Stripe"}
local held={}
local removeAt=nil
local function handleKey(key)
 if held[key] then return end
 held[key]=true
 if key==KEY_X then H.Enabled=not H.Enabled
 elseif key==KEY_SPACE then H.ShowCollisions=not H.ShowCollisions
 elseif key==KEY_F7 then Coach.enabled=not Coach.enabled
 elseif key==KEY_G then
  local i=1
  for n,g in ipairs(GROUPS) do if g==H.Group then i=n end end
  H.Group=GROUPS[i%#GROUPS+1]
 elseif key==KEY_O then removeAt=tick()+REMOVE_HOLD end
end
local function releaseKey(key)
 held[key]=nil
 if key==KEY_O then removeAt=nil end
end
local VK={[0x58]=KEY_X,[0x4F]=KEY_O,[0x20]=KEY_SPACE,[0x76]=KEY_F7,[0x48]=KEY_G}
task.spawn(function()
 local was={}
 while H.Running do
  for vk,key in pairs(VK) do
   local ok,down=pcall(iskeypressed,vk)
   down=ok and down==true
   if down and not was[vk] then pcall(handleKey,key) end
   if not down and was[vk] then pcall(releaseKey,key) end
   was[vk]=down
  end
  task.wait(0.03)
 end
end)

local function instantLines(input)
 local white=nil
 for _,b in ipairs(input.balls) do if b.id==0 then white=b break end end
 if not white then return nil end
 local dx,dy=input.dir.x,input.dir.y
 local d,target=firstContact(input.balls,white.x,white.y,dx,dy)
 if not d then return nil end
 local gx,gy=white.x+dx*d,white.y+dy*d
 local out={cue={a=V(white.x,white.y),b=V(gx,gy)},ghost=V(gx,gy),target=target}
 local obj=nil
 if target then for _,b in ipairs(input.balls) do if b.id==target then obj=b end end end
 if obj then
  local ox,oy=obj.x-gx,obj.y-gy
  local ol=math.sqrt(ox*ox+oy*oy)
  if ol>1e-9 then ox,oy=ox/ol,oy/ol end
  local od=firstContact(input.balls,obj.x+ox*0.001,obj.y+oy*0.001,ox,oy,target,true)
  if od then out.object={a=V(obj.x,obj.y),b=V(obj.x+ox*od,obj.y+oy*od)} end
  local sh=dx*ox+dy*oy
  local cx,cy=dx-sh*ox,dy-sh*oy
  local cl=math.sqrt(cx*cx+cy*cy)
  if cl>=0.001 then
   cx,cy=cx/cl,cy/cl
   local cd=firstContact(input.balls,gx+cx*0.001,gy+cy*0.001,cx,cy,target,true)
   if cd then out.after={a=V(gx,gy),b=V(gx+cx*cd,gy+cy*cd)} end
  end
 end
 return out
end
local function isFresh(p,l)
 if not p or not l or p.ballsKey~=l.ballsKey or p.shotKey~=l.shotKey then return false end
 local d=math.abs(p.angle-l.angle)
 if d>math.pi then d=2*math.pi-d end
 return d<0.0035
end
local function render()
 snapshot()
 H.CurrentInput=latest
 local mainCount,extraCount=0,0
 local ready=eightIsReady(currentBalls,ownGroup)
 local nine=ownGroup=="NineBall"
 local lowest=nine and lowestBall(currentBalls) or nil
 local eightRisk=not nine and not ready
 local fresh=H.Enabled and isFresh(preview,latest)
 if fresh then
  H.Stats.previewStatus="Ready"
  local guide,actual=preview.guide,preview.actual
  local live={}
  for _,ball in ipairs(currentBalls) do live[ball.id]=ball end
  local primary=guide.firstContact
  local eightDanger=primary==8 and eightRisk
  local nineFoul=nine and primary~=nil and lowest~=nil and primary~=lowest
  local wrong=ballSide(primary,ownGroup,ready)=="Opponent"
  local mainColor=(wrong or eightDanger or nineFoul) and red or yellow
  local function mainLine(s)
   if mainCount<#lines then mainCount=mainCount+1 drawLine(lines[mainCount],s,mainColor) end
  end
  local cueGuide=guide.byId[0]
  if cueGuide then for _,s in ipairs(cueGuide.paths) do if not s.afterContact then mainLine(s) end end end
  local target=primary and guide.byId[primary]
  if target then for _,s in ipairs(target.paths) do mainLine(s) end end
  if guide.contact and not wrong and not eightDanger and not nineFoul then drawCircle(ghost,{p=guide.contact,r=C.R},yellow) end
  local white=actual.byId[0]
  if white and white.pocketed and live[0] then drawBadge(warningDrawings.white,live[0],"WARNING") end
  local eight=actual.byId[8]
  if eight and eight.pocketed and eightRisk and live[8] then drawBadge(warningDrawings.eight,live[8],"WARNING") end
  for _,ball in ipairs(currentBalls) do
   local predicted=actual.byId[ball.id]
   if ball.id~=0 and predicted and predicted.pocketed and pocketDrawings[ball.id] then
    if safePocket(actual,ball.id,ownGroup,ready,lowest) then drawBadge(pocketDrawings[ball.id],ball,"SAFE",green)
    elseif ballSide(ball.id,ownGroup,ready)=="Opponent" then drawBadge(pocketDrawings[ball.id],ball,"!",cyan) end
   end
  end
  for _,ball in ipairs(actual.balls) do
   if markers[ball.id+1] and not ball.offTable and showBallPreview(ball,primary,H.ShowCollisions,not eightRisk) then
    drawCircle(markers[ball.id+1],ball,markerColor(ball,primary,ownGroup,ready,H.ShowCollisions))
   end
  end
  for _,ball in ipairs(actual.balls) do
   if ball.id~=0 and ball.moved and ball.id~=primary and (H.ShowCollisions or (ball.id==8 and eightRisk)) then
    local color=pathColor(ball.id,ownGroup,ready)
    for _,s in ipairs(ball.paths) do
     if extraCount>=#extraLines then break end
     extraCount=extraCount+1
     drawLine(extraLines[extraCount],s,color)
    end
   end
  end
 end
 if H.Enabled and latest and not fresh then
  local g=instantLines(latest)
  if g then
   local target=g.target
   local danger=ballSide(target,ownGroup,ready)=="Opponent" or (target==8 and eightRisk) or (nine and target and lowest and target~=lowest)
   local col=danger and red or yellow
   drawLine(lines[1],g.cue,col)
   if g.object then drawLine(lines[2],g.object,col) end
   if g.after then drawLine(lines[3],g.after,whiteColor) end
   if target and not danger then drawCircle(ghost,{p=g.ghost,r=C.R},yellow) end
   H.Stats.previewStatus="Aiming"
  end
 end
 local advice=Coach.draw()
 Coach.summary=advice~="" and advice:gsub(" | $","") or (not Coach.enabled and "Advisor paused" or H.Stats.previewStatus)
 if not H.Enabled then Coach.summary="Preview paused"
 elseif H.Waiting then Coach.summary="Waiting for table" end
 endFrame()
end
local elapsed=0
task.spawn(function()
 while H.Running do
  if H.Gone() then H.Teleporting=true pcall(H.Stop) break end
  task.wait(0.1)
 end
end)
connections[#connections+1]=RS.RenderStepped:Connect(function(dt)
 if not H.Running or H.Teleporting then return end
 if removeAt and tick()>=removeAt then
  removeAt=nil
  local ok,down=pcall(iskeypressed,0x4F)
  if not ok or down then H.Stop() return end
 end
 elapsed=elapsed+(finite(dt) and dt or 0.016)
 if elapsed<0.03 then return end
 elapsed=0
 local ok,err=pcall(render)
 if not ok then
  H.Stats.error=tostring(err)
  hideAll()
  Coach.summary="Preview unavailable"
 else H.Stats.error=nil end
end)
print("Lucky 8 helper "..H.Version.." loaded. SPACE extra lines / H group / X toggle / F7 advisor / hold O remove.")

-- Fluent UI adapted from https://github.com/ars240/Fluent-UI/blob/main/fluent.lua
-- Private window state, no remote assets, cache, or config writes.
local function createLibrary()
 local _G,Fluent={},nil
 local function offline() return nil end
 local readfile,writefile,makefolder,setclipboard=offline,offline,offline,offline
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Mouse
pcall(function() Mouse=LocalPlayer:GetMouse() end)
local rawKey,rawActive,rawLeft,rawRight=iskeypressed,isrbxactive,ismouse1pressed,ismouse2pressed
local function pressed(fn,...)
 if type(fn)~="function" then return false end
 local ok,v=pcall(fn,...)
 return ok and (v==true or (type(v)=="number" and v~=0))
end
local function iskeypressed(vk) return pressed(rawKey,vk) end
local function isrbxactive()
 if type(rawActive)~="function" then return true end
 local ok,v=pcall(rawActive)
 return not ok or (v~=false and v~=0)
end
local function ismouse1pressed() return pressed(rawLeft) or iskeypressed(1) end
local function ismouse2pressed() return pressed(rawRight) end

Fluent = {}
local UI = Fluent

local Theme = {
    Accent = Color3.fromRGB(96, 205, 255),
    WindowBg = Color3.fromRGB(36, 36, 36),
    WindowBorder = Color3.fromRGB(0, 0, 0),
    TitleBarLine = Color3.fromRGB(75, 75, 75),
    RailLine = Color3.fromRGB(60, 60, 60),
    Title = Color3.fromRGB(240, 240, 240),
    SubText = Color3.fromRGB(170, 170, 170),
    TabText = Color3.fromRGB(150, 150, 150),
    TabTextActive = Color3.fromRGB(240, 240, 240),
    TabHighlight = Color3.fromRGB(130, 130, 130),
    Element = Color3.fromRGB(130, 130, 130),
    ElementBorder = Color3.fromRGB(20, 20, 20),
    Text = Color3.fromRGB(240, 240, 240),
    ToggleSlider = Color3.fromRGB(120, 120, 120),
    ToggleKnobOn = Color3.fromRGB(10, 10, 10),
    Control = Color3.fromRGB(66, 66, 66),
    OverlayBg = Color3.fromRGB(42, 42, 42),
    OverlayBorder = Color3.fromRGB(20, 20, 20),
}

local OP = {
    Window = 0.99,
    Border = 0.40,
    Element = 0.16,
    ElementHover = 0.26,
    Rail = 0.5,
    TabActive = 0.16,
    TabHover = 0.09,
    Control = 0.85,
    Overlay = 0.99,
}

local Palettes = {
    Dark = {},
    ["Sakura"] = { Accent = Color3.fromRGB(255, 95, 190), WindowBg = Color3.fromRGB(26, 20, 26), WindowBorder = Color3.fromRGB(70, 40, 62), TitleBarLine = Color3.fromRGB(62, 42, 58), RailLine = Color3.fromRGB(62, 42, 58),
        Title = Color3.fromRGB(240, 240, 240), SubText = Color3.fromRGB(172, 150, 166), TabText = Color3.fromRGB(150, 120, 142), TabTextActive = Color3.fromRGB(240, 240, 240), TabHighlight = Color3.fromRGB(96, 58, 88),
        Element = Color3.fromRGB(86, 56, 80), ElementBorder = Color3.fromRGB(22, 14, 20), Text = Color3.fromRGB(240, 240, 240), ToggleSlider = Color3.fromRGB(255, 95, 190), ToggleKnobOn = Color3.fromRGB(26, 20, 26),
        Control = Color3.fromRGB(64, 44, 60), OverlayBg = Color3.fromRGB(32, 24, 31), OverlayBorder = Color3.fromRGB(22, 14, 20) },
    ["Blood Red"] = { Accent = Color3.fromRGB(220, 40, 50), WindowBg = Color3.fromRGB(22, 14, 15), WindowBorder = Color3.fromRGB(70, 28, 30), TitleBarLine = Color3.fromRGB(60, 32, 34), RailLine = Color3.fromRGB(60, 32, 34),
        Title = Color3.fromRGB(240, 240, 240), SubText = Color3.fromRGB(170, 140, 141), TabText = Color3.fromRGB(150, 115, 116), TabTextActive = Color3.fromRGB(240, 240, 240), TabHighlight = Color3.fromRGB(90, 40, 44),
        Element = Color3.fromRGB(80, 40, 42), ElementBorder = Color3.fromRGB(20, 10, 11), Text = Color3.fromRGB(240, 240, 240), ToggleSlider = Color3.fromRGB(220, 40, 50), ToggleKnobOn = Color3.fromRGB(22, 14, 15),
        Control = Color3.fromRGB(62, 34, 36), OverlayBg = Color3.fromRGB(28, 18, 19), OverlayBorder = Color3.fromRGB(20, 10, 11) },
    ["Midnight"] = { Accent = Color3.fromRGB(60, 130, 255), WindowBg = Color3.fromRGB(13, 17, 28), WindowBorder = Color3.fromRGB(30, 44, 78), TitleBarLine = Color3.fromRGB(32, 42, 68), RailLine = Color3.fromRGB(32, 42, 68),
        Title = Color3.fromRGB(240, 240, 240), SubText = Color3.fromRGB(140, 152, 180), TabText = Color3.fromRGB(112, 126, 158), TabTextActive = Color3.fromRGB(240, 240, 240), TabHighlight = Color3.fromRGB(40, 58, 100),
        Element = Color3.fromRGB(38, 54, 92), ElementBorder = Color3.fromRGB(9, 12, 22), Text = Color3.fromRGB(240, 240, 240), ToggleSlider = Color3.fromRGB(60, 130, 255), ToggleKnobOn = Color3.fromRGB(13, 17, 28),
        Control = Color3.fromRGB(30, 42, 70), OverlayBg = Color3.fromRGB(18, 23, 38), OverlayBorder = Color3.fromRGB(9, 12, 22) },
    ["Emerald"] = { Accent = Color3.fromRGB(50, 210, 130), WindowBg = Color3.fromRGB(16, 24, 20), WindowBorder = Color3.fromRGB(36, 64, 50), TitleBarLine = Color3.fromRGB(34, 56, 44), RailLine = Color3.fromRGB(34, 56, 44),
        Title = Color3.fromRGB(240, 240, 240), SubText = Color3.fromRGB(150, 176, 162), TabText = Color3.fromRGB(120, 150, 134), TabTextActive = Color3.fromRGB(240, 240, 240), TabHighlight = Color3.fromRGB(48, 86, 66),
        Element = Color3.fromRGB(44, 76, 60), ElementBorder = Color3.fromRGB(10, 18, 14), Text = Color3.fromRGB(240, 240, 240), ToggleSlider = Color3.fromRGB(50, 210, 130), ToggleKnobOn = Color3.fromRGB(16, 24, 20),
        Control = Color3.fromRGB(36, 58, 46), OverlayBg = Color3.fromRGB(22, 32, 27), OverlayBorder = Color3.fromRGB(10, 18, 14) },
    Vynixu = {
        Accent = Color3.fromRGB(90, 235, 45), WindowBg = Color3.fromRGB(30, 30, 30), WindowBorder = Color3.fromRGB(60, 60, 60), TitleBarLine = Color3.fromRGB(65, 65, 65), RailLine = Color3.fromRGB(60, 60, 60),
        Title = Color3.fromRGB(240, 240, 240), SubText = Color3.fromRGB(150, 150, 150), TabText = Color3.fromRGB(110, 110, 110), TabTextActive = Color3.fromRGB(240, 240, 240), TabHighlight = Color3.fromRGB(70, 70, 70),
        Element = Color3.fromRGB(70, 70, 70), ElementBorder = Color3.fromRGB(25, 25, 25), Text = Color3.fromRGB(240, 240, 240), ToggleSlider = Color3.fromRGB(90, 235, 45), ToggleKnobOn = Color3.fromRGB(30, 30, 30),
        Control = Color3.fromRGB(70, 70, 70), OverlayBg = Color3.fromRGB(35, 35, 35), OverlayBorder = Color3.fromRGB(25, 25, 25),
    },
    Abyss = {
        Accent = Color3.fromRGB(102, 136, 204), WindowBg = Color3.fromRGB(0, 12, 24), WindowBorder = Color3.fromRGB(43, 43, 74), TitleBarLine = Color3.fromRGB(43, 43, 74), RailLine = Color3.fromRGB(43, 43, 74),
        Title = Color3.fromRGB(102, 136, 204), SubText = Color3.fromRGB(64, 99, 133), TabText = Color3.fromRGB(128, 162, 194), TabTextActive = Color3.fromRGB(102, 136, 204), TabHighlight = Color3.fromRGB(24, 31, 47),
        Element = Color3.fromRGB(24, 31, 47), ElementBorder = Color3.fromRGB(43, 43, 74), Text = Color3.fromRGB(102, 136, 204), ToggleSlider = Color3.fromRGB(0, 99, 165), ToggleKnobOn = Color3.fromRGB(24, 31, 47),
        Control = Color3.fromRGB(24, 31, 47), OverlayBg = Color3.fromRGB(24, 31, 47), OverlayBorder = Color3.fromRGB(43, 43, 74),
    },
    Typewriter = {
        Accent = Color3.fromRGB(97, 161, 107), WindowBg = Color3.fromRGB(252, 245, 228), WindowBorder = Color3.fromRGB(189, 189, 189), TitleBarLine = Color3.fromRGB(189, 189, 189), RailLine = Color3.fromRGB(189, 189, 189),
        Title = Color3.fromRGB(104, 104, 104), SubText = Color3.fromRGB(170, 170, 170), TabText = Color3.fromRGB(109, 180, 120), TabTextActive = Color3.fromRGB(104, 104, 104), TabHighlight = Color3.fromRGB(255, 255, 255),
        Element = Color3.fromRGB(255, 255, 255), ElementBorder = Color3.fromRGB(200, 200, 200), Text = Color3.fromRGB(104, 104, 104), ToggleSlider = Color3.fromRGB(97, 161, 107), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(242, 243, 245), OverlayBorder = Color3.fromRGB(200, 200, 200),
    },
    ["Dark Typewriter"] = {
        Accent = Color3.fromRGB(109, 180, 120), WindowBg = Color3.fromRGB(38, 38, 38), WindowBorder = Color3.fromRGB(85, 85, 85), TitleBarLine = Color3.fromRGB(85, 85, 85), RailLine = Color3.fromRGB(85, 85, 85),
        Title = Color3.fromRGB(197, 184, 161), SubText = Color3.fromRGB(158, 158, 158), TabText = Color3.fromRGB(109, 180, 120), TabTextActive = Color3.fromRGB(197, 184, 161), TabHighlight = Color3.fromRGB(42, 42, 42),
        Element = Color3.fromRGB(42, 42, 42), ElementBorder = Color3.fromRGB(51, 51, 51), Text = Color3.fromRGB(197, 184, 161), ToggleSlider = Color3.fromRGB(103, 169, 113), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(42, 42, 42), OverlayBg = Color3.fromRGB(42, 42, 42), OverlayBorder = Color3.fromRGB(51, 51, 51),
    },
    Darker = { WindowBg = Color3.fromRGB(24, 24, 24), OverlayBg = Color3.fromRGB(30, 30, 30), Control = Color3.fromRGB(50, 50, 50) },
    Aqua = { Accent = Color3.fromRGB(38, 200, 200) },
    Amethyst = { Accent = Color3.fromRGB(170, 120, 255) },
    Rose = { Accent = Color3.fromRGB(255, 120, 165) },
    Ocean = { Accent = Color3.fromRGB(80, 150, 255), WindowBg = Color3.fromRGB(28, 32, 40), OverlayBg = Color3.fromRGB(34, 39, 48) },
    ["Adapta Nokto"] = {
        Accent = Color3.fromRGB(236, 106, 63), WindowBg = Color3.fromRGB(49, 49, 46), WindowBorder = Color3.fromRGB(64, 63, 58), TitleBarLine = Color3.fromRGB(64, 63, 58), RailLine = Color3.fromRGB(64, 63, 58),
        Title = Color3.fromRGB(221, 221, 221), SubText = Color3.fromRGB(116, 124, 132), TabText = Color3.fromRGB(221, 221, 221), TabTextActive = Color3.fromRGB(221, 221, 221), TabHighlight = Color3.fromRGB(64, 63, 58),
        Element = Color3.fromRGB(55, 54, 51), ElementBorder = Color3.fromRGB(64, 63, 58), Text = Color3.fromRGB(221, 221, 221), ToggleSlider = Color3.fromRGB(236, 106, 63), ToggleKnobOn = Color3.fromRGB(49, 49, 46),
        Control = Color3.fromRGB(55, 54, 51), OverlayBg = Color3.fromRGB(55, 54, 51), OverlayBorder = Color3.fromRGB(64, 63, 58),
    },
    ["Ambiance"] = {
        Accent = Color3.fromRGB(0, 188, 212), WindowBg = Color3.fromRGB(41, 53, 59), WindowBorder = Color3.fromRGB(34, 45, 50), TitleBarLine = Color3.fromRGB(34, 45, 50), RailLine = Color3.fromRGB(34, 45, 50),
        Title = Color3.fromRGB(238, 255, 255), SubText = Color3.fromRGB(84, 110, 122), TabText = Color3.fromRGB(238, 255, 255), TabTextActive = Color3.fromRGB(238, 255, 255), TabHighlight = Color3.fromRGB(45, 59, 66),
        Element = Color3.fromRGB(36, 48, 53), ElementBorder = Color3.fromRGB(34, 45, 50), Text = Color3.fromRGB(238, 255, 255), ToggleSlider = Color3.fromRGB(0, 188, 212), ToggleKnobOn = Color3.fromRGB(41, 53, 59),
        Control = Color3.fromRGB(36, 48, 53), OverlayBg = Color3.fromRGB(36, 48, 53), OverlayBorder = Color3.fromRGB(34, 45, 50),
    },
    ["Amethyst Dark"] = {
        Accent = Color3.fromRGB(177, 51, 255), WindowBg = Color3.fromRGB(18, 0, 36), WindowBorder = Color3.fromRGB(77, 5, 123), TitleBarLine = Color3.fromRGB(77, 5, 123), RailLine = Color3.fromRGB(77, 5, 123),
        Title = Color3.fromRGB(233, 217, 242), SubText = Color3.fromRGB(158, 133, 173), TabText = Color3.fromRGB(233, 217, 242), TabTextActive = Color3.fromRGB(233, 217, 242), TabHighlight = Color3.fromRGB(77, 5, 123),
        Element = Color3.fromRGB(37, 1, 60), ElementBorder = Color3.fromRGB(77, 5, 123), Text = Color3.fromRGB(233, 217, 242), ToggleSlider = Color3.fromRGB(125, 22, 191), ToggleKnobOn = Color3.fromRGB(18, 0, 36),
        Control = Color3.fromRGB(37, 1, 60), OverlayBg = Color3.fromRGB(37, 1, 60), OverlayBorder = Color3.fromRGB(77, 5, 123),
    },
    ["Arc Dark"] = {
        Accent = Color3.fromRGB(82, 148, 226), WindowBg = Color3.fromRGB(56, 60, 74), WindowBorder = Color3.fromRGB(64, 79, 125), TitleBarLine = Color3.fromRGB(64, 79, 125), RailLine = Color3.fromRGB(64, 79, 125),
        Title = Color3.fromRGB(162, 162, 162), SubText = Color3.fromRGB(114, 133, 183), TabText = Color3.fromRGB(162, 162, 162), TabTextActive = Color3.fromRGB(162, 162, 162), TabHighlight = Color3.fromRGB(75, 81, 98),
        Element = Color3.fromRGB(75, 81, 98), ElementBorder = Color3.fromRGB(64, 79, 125), Text = Color3.fromRGB(162, 162, 162), ToggleSlider = Color3.fromRGB(82, 148, 226), ToggleKnobOn = Color3.fromRGB(56, 60, 74),
        Control = Color3.fromRGB(75, 81, 98), OverlayBg = Color3.fromRGB(75, 81, 98), OverlayBorder = Color3.fromRGB(64, 79, 125),
    },
    ["DuoTone Dark Earth"] = {
        Accent = Color3.fromRGB(254, 203, 82), WindowBg = Color3.fromRGB(44, 40, 38), WindowBorder = Color3.fromRGB(72, 65, 61), TitleBarLine = Color3.fromRGB(72, 65, 61), RailLine = Color3.fromRGB(72, 65, 61),
        Title = Color3.fromRGB(189, 152, 127), SubText = Color3.fromRGB(86, 75, 67), TabText = Color3.fromRGB(189, 152, 127), TabTextActive = Color3.fromRGB(189, 152, 127), TabHighlight = Color3.fromRGB(77, 70, 66),
        Element = Color3.fromRGB(53, 48, 45), ElementBorder = Color3.fromRGB(72, 65, 61), Text = Color3.fromRGB(189, 152, 127), ToggleSlider = Color3.fromRGB(254, 203, 82), ToggleKnobOn = Color3.fromRGB(44, 40, 38),
        Control = Color3.fromRGB(53, 48, 45), OverlayBg = Color3.fromRGB(53, 48, 45), OverlayBorder = Color3.fromRGB(72, 65, 61),
    },
    ["DuoTone Dark Forest"] = {
        Accent = Color3.fromRGB(231, 249, 139), WindowBg = Color3.fromRGB(42, 45, 42), WindowBorder = Color3.fromRGB(66, 72, 66), TitleBarLine = Color3.fromRGB(66, 72, 66), RailLine = Color3.fromRGB(66, 72, 66),
        Title = Color3.fromRGB(169, 188, 169), SubText = Color3.fromRGB(88, 95, 88), TabText = Color3.fromRGB(169, 188, 169), TabTextActive = Color3.fromRGB(169, 188, 169), TabHighlight = Color3.fromRGB(71, 77, 71),
        Element = Color3.fromRGB(49, 53, 49), ElementBorder = Color3.fromRGB(66, 72, 66), Text = Color3.fromRGB(169, 188, 169), ToggleSlider = Color3.fromRGB(231, 249, 139), ToggleKnobOn = Color3.fromRGB(42, 45, 42),
        Control = Color3.fromRGB(49, 53, 49), OverlayBg = Color3.fromRGB(49, 53, 49), OverlayBorder = Color3.fromRGB(66, 72, 66),
    },
    ["DuoTone Dark Sea"] = {
        Accent = Color3.fromRGB(52, 254, 187), WindowBg = Color3.fromRGB(29, 38, 47), WindowBorder = Color3.fromRGB(48, 63, 79), TitleBarLine = Color3.fromRGB(48, 63, 79), RailLine = Color3.fromRGB(48, 63, 79),
        Title = Color3.fromRGB(136, 180, 231), SubText = Color3.fromRGB(68, 76, 85), TabText = Color3.fromRGB(136, 180, 231), TabTextActive = Color3.fromRGB(136, 180, 231), TabHighlight = Color3.fromRGB(53, 68, 84),
        Element = Color3.fromRGB(35, 45, 56), ElementBorder = Color3.fromRGB(48, 63, 79), Text = Color3.fromRGB(136, 180, 231), ToggleSlider = Color3.fromRGB(52, 254, 187), ToggleKnobOn = Color3.fromRGB(29, 38, 47),
        Control = Color3.fromRGB(35, 45, 56), OverlayBg = Color3.fromRGB(35, 45, 56), OverlayBorder = Color3.fromRGB(48, 63, 79),
    },
    ["DuoTone Dark Sky"] = {
        Accent = Color3.fromRGB(254, 195, 143), WindowBg = Color3.fromRGB(44, 39, 52), WindowBorder = Color3.fromRGB(68, 61, 81), TitleBarLine = Color3.fromRGB(68, 61, 81), RailLine = Color3.fromRGB(68, 61, 81),
        Title = Color3.fromRGB(202, 178, 250), SubText = Color3.fromRGB(84, 77, 96), TabText = Color3.fromRGB(202, 178, 250), TabTextActive = Color3.fromRGB(202, 178, 250), TabHighlight = Color3.fromRGB(73, 66, 86),
        Element = Color3.fromRGB(52, 46, 61), ElementBorder = Color3.fromRGB(68, 61, 81), Text = Color3.fromRGB(202, 178, 250), ToggleSlider = Color3.fromRGB(254, 195, 143), ToggleKnobOn = Color3.fromRGB(44, 39, 52),
        Control = Color3.fromRGB(52, 46, 61), OverlayBg = Color3.fromRGB(52, 46, 61), OverlayBorder = Color3.fromRGB(68, 61, 81),
    },
    ["DuoTone Dark Space"] = {
        Accent = Color3.fromRGB(254, 119, 52), WindowBg = Color3.fromRGB(36, 36, 46), WindowBorder = Color3.fromRGB(58, 58, 74), TitleBarLine = Color3.fromRGB(58, 58, 74), RailLine = Color3.fromRGB(58, 58, 74),
        Title = Color3.fromRGB(134, 134, 203), SubText = Color3.fromRGB(73, 73, 90), TabText = Color3.fromRGB(134, 134, 203), TabTextActive = Color3.fromRGB(134, 134, 203), TabHighlight = Color3.fromRGB(63, 63, 79),
        Element = Color3.fromRGB(43, 43, 54), ElementBorder = Color3.fromRGB(58, 58, 74), Text = Color3.fromRGB(134, 134, 203), ToggleSlider = Color3.fromRGB(254, 119, 52), ToggleKnobOn = Color3.fromRGB(36, 36, 46),
        Control = Color3.fromRGB(43, 43, 54), OverlayBg = Color3.fromRGB(43, 43, 54), OverlayBorder = Color3.fromRGB(58, 58, 74),
    },
    ["Elementary"] = {
        Accent = Color3.fromRGB(203, 82, 38), WindowBg = Color3.fromRGB(239, 240, 241), WindowBorder = Color3.fromRGB(233, 209, 141), TitleBarLine = Color3.fromRGB(233, 209, 141), RailLine = Color3.fromRGB(233, 209, 141),
        Title = Color3.fromRGB(94, 94, 94), SubText = Color3.fromRGB(147, 161, 161), TabText = Color3.fromRGB(94, 94, 94), TabTextActive = Color3.fromRGB(94, 94, 94), TabHighlight = Color3.fromRGB(214, 214, 214),
        Element = Color3.fromRGB(253, 246, 227), ElementBorder = Color3.fromRGB(233, 209, 141), Text = Color3.fromRGB(94, 94, 94), ToggleSlider = Color3.fromRGB(203, 82, 38), ToggleKnobOn = Color3.fromRGB(253, 246, 227),
        Control = Color3.fromRGB(251, 239, 206), OverlayBg = Color3.fromRGB(251, 239, 206), OverlayBorder = Color3.fromRGB(233, 209, 141),
    },
    ["GitHub Dark Colorblind"] = {
        Accent = Color3.fromRGB(31, 111, 235), WindowBg = Color3.fromRGB(1, 4, 9), WindowBorder = Color3.fromRGB(48, 54, 61), TitleBarLine = Color3.fromRGB(48, 54, 61), RailLine = Color3.fromRGB(48, 54, 61),
        Title = Color3.fromRGB(201, 209, 217), SubText = Color3.fromRGB(139, 148, 158), TabText = Color3.fromRGB(201, 209, 217), TabTextActive = Color3.fromRGB(201, 209, 217), TabHighlight = Color3.fromRGB(110, 118, 129),
        Element = Color3.fromRGB(22, 27, 34), ElementBorder = Color3.fromRGB(48, 54, 61), Text = Color3.fromRGB(201, 209, 217), ToggleSlider = Color3.fromRGB(31, 111, 235), ToggleKnobOn = Color3.fromRGB(13, 17, 23),
        Control = Color3.fromRGB(22, 27, 34), OverlayBg = Color3.fromRGB(22, 27, 34), OverlayBorder = Color3.fromRGB(48, 54, 61),
    },
    ["GitHub Dark Default"] = {
        Accent = Color3.fromRGB(31, 111, 235), WindowBg = Color3.fromRGB(1, 4, 9), WindowBorder = Color3.fromRGB(48, 54, 61), TitleBarLine = Color3.fromRGB(48, 54, 61), RailLine = Color3.fromRGB(48, 54, 61),
        Title = Color3.fromRGB(230, 237, 243), SubText = Color3.fromRGB(125, 133, 144), TabText = Color3.fromRGB(230, 237, 243), TabTextActive = Color3.fromRGB(230, 237, 243), TabHighlight = Color3.fromRGB(110, 118, 129),
        Element = Color3.fromRGB(22, 27, 34), ElementBorder = Color3.fromRGB(48, 54, 61), Text = Color3.fromRGB(230, 237, 243), ToggleSlider = Color3.fromRGB(31, 111, 235), ToggleKnobOn = Color3.fromRGB(13, 17, 23),
        Control = Color3.fromRGB(22, 27, 34), OverlayBg = Color3.fromRGB(22, 27, 34), OverlayBorder = Color3.fromRGB(48, 54, 61),
    },
    ["GitHub Dark Dimmed"] = {
        Accent = Color3.fromRGB(49, 109, 202), WindowBg = Color3.fromRGB(28, 33, 40), WindowBorder = Color3.fromRGB(68, 76, 86), TitleBarLine = Color3.fromRGB(68, 76, 86), RailLine = Color3.fromRGB(68, 76, 86),
        Title = Color3.fromRGB(173, 186, 199), SubText = Color3.fromRGB(118, 131, 144), TabText = Color3.fromRGB(173, 186, 199), TabTextActive = Color3.fromRGB(173, 186, 199), TabHighlight = Color3.fromRGB(99, 110, 123),
        Element = Color3.fromRGB(45, 51, 59), ElementBorder = Color3.fromRGB(68, 76, 86), Text = Color3.fromRGB(173, 186, 199), ToggleSlider = Color3.fromRGB(49, 109, 202), ToggleKnobOn = Color3.fromRGB(34, 39, 46),
        Control = Color3.fromRGB(45, 51, 59), OverlayBg = Color3.fromRGB(45, 51, 59), OverlayBorder = Color3.fromRGB(68, 76, 86),
    },
    ["GitHub Dark High Contrast"] = {
        Accent = Color3.fromRGB(64, 158, 255), WindowBg = Color3.fromRGB(1, 4, 9), WindowBorder = Color3.fromRGB(122, 130, 142), TitleBarLine = Color3.fromRGB(122, 130, 142), RailLine = Color3.fromRGB(122, 130, 142),
        Title = Color3.fromRGB(240, 243, 246), SubText = Color3.fromRGB(240, 243, 246), TabText = Color3.fromRGB(240, 243, 246), TabTextActive = Color3.fromRGB(240, 243, 246), TabHighlight = Color3.fromRGB(158, 167, 179),
        Element = Color3.fromRGB(39, 43, 51), ElementBorder = Color3.fromRGB(122, 130, 142), Text = Color3.fromRGB(240, 243, 246), ToggleSlider = Color3.fromRGB(64, 158, 255), ToggleKnobOn = Color3.fromRGB(10, 12, 16),
        Control = Color3.fromRGB(39, 43, 51), OverlayBg = Color3.fromRGB(39, 43, 51), OverlayBorder = Color3.fromRGB(122, 130, 142),
    },
    ["GitHub Dark"] = {
        Accent = Color3.fromRGB(0, 92, 197), WindowBg = Color3.fromRGB(31, 36, 40), WindowBorder = Color3.fromRGB(27, 31, 35), TitleBarLine = Color3.fromRGB(27, 31, 35), RailLine = Color3.fromRGB(27, 31, 35),
        Title = Color3.fromRGB(209, 213, 218), SubText = Color3.fromRGB(149, 157, 165), TabText = Color3.fromRGB(225, 228, 232), TabTextActive = Color3.fromRGB(209, 213, 218), TabHighlight = Color3.fromRGB(40, 46, 52),
        Element = Color3.fromRGB(47, 54, 61), ElementBorder = Color3.fromRGB(27, 31, 35), Text = Color3.fromRGB(209, 213, 218), ToggleSlider = Color3.fromRGB(0, 92, 197), ToggleKnobOn = Color3.fromRGB(47, 54, 61),
        Control = Color3.fromRGB(47, 54, 61), OverlayBg = Color3.fromRGB(47, 54, 61), OverlayBorder = Color3.fromRGB(27, 31, 35),
    },
    ["GitHub Light Colorblind"] = {
        Accent = Color3.fromRGB(9, 105, 218), WindowBg = Color3.fromRGB(246, 248, 250), WindowBorder = Color3.fromRGB(208, 215, 222), TitleBarLine = Color3.fromRGB(208, 215, 222), RailLine = Color3.fromRGB(208, 215, 222),
        Title = Color3.fromRGB(36, 41, 47), SubText = Color3.fromRGB(87, 96, 106), TabText = Color3.fromRGB(36, 41, 47), TabTextActive = Color3.fromRGB(36, 41, 47), TabHighlight = Color3.fromRGB(234, 238, 242),
        Element = Color3.fromRGB(255, 255, 255), ElementBorder = Color3.fromRGB(208, 215, 222), Text = Color3.fromRGB(36, 41, 47), ToggleSlider = Color3.fromRGB(9, 105, 218), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(208, 215, 222),
    },
    ["GitHub Light Default"] = {
        Accent = Color3.fromRGB(9, 105, 218), WindowBg = Color3.fromRGB(246, 248, 250), WindowBorder = Color3.fromRGB(208, 215, 222), TitleBarLine = Color3.fromRGB(208, 215, 222), RailLine = Color3.fromRGB(208, 215, 222),
        Title = Color3.fromRGB(31, 35, 40), SubText = Color3.fromRGB(101, 109, 118), TabText = Color3.fromRGB(31, 35, 40), TabTextActive = Color3.fromRGB(31, 35, 40), TabHighlight = Color3.fromRGB(234, 238, 242),
        Element = Color3.fromRGB(255, 255, 255), ElementBorder = Color3.fromRGB(208, 215, 222), Text = Color3.fromRGB(31, 35, 40), ToggleSlider = Color3.fromRGB(9, 105, 218), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(208, 215, 222),
    },
    ["GitHub Light High Contrast"] = {
        Accent = Color3.fromRGB(3, 73, 180), WindowBg = Color3.fromRGB(255, 255, 255), WindowBorder = Color3.fromRGB(32, 37, 44), TitleBarLine = Color3.fromRGB(32, 37, 44), RailLine = Color3.fromRGB(32, 37, 44),
        Title = Color3.fromRGB(14, 17, 22), SubText = Color3.fromRGB(102, 112, 123), TabText = Color3.fromRGB(14, 17, 22), TabTextActive = Color3.fromRGB(14, 17, 22), TabHighlight = Color3.fromRGB(231, 236, 240),
        Element = Color3.fromRGB(255, 255, 255), ElementBorder = Color3.fromRGB(32, 37, 44), Text = Color3.fromRGB(14, 17, 22), ToggleSlider = Color3.fromRGB(3, 73, 180), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(32, 37, 44),
    },
    ["GitHub Light"] = {
        Accent = Color3.fromRGB(33, 136, 255), WindowBg = Color3.fromRGB(246, 248, 250), WindowBorder = Color3.fromRGB(225, 228, 232), TitleBarLine = Color3.fromRGB(225, 228, 232), RailLine = Color3.fromRGB(225, 228, 232),
        Title = Color3.fromRGB(36, 41, 46), SubText = Color3.fromRGB(106, 115, 125), TabText = Color3.fromRGB(47, 54, 61), TabTextActive = Color3.fromRGB(36, 41, 46), TabHighlight = Color3.fromRGB(235, 240, 244),
        Element = Color3.fromRGB(250, 251, 252), ElementBorder = Color3.fromRGB(225, 228, 232), Text = Color3.fromRGB(36, 41, 46), ToggleSlider = Color3.fromRGB(33, 136, 255), ToggleKnobOn = Color3.fromRGB(250, 251, 252),
        Control = Color3.fromRGB(250, 251, 252), OverlayBg = Color3.fromRGB(250, 251, 252), OverlayBorder = Color3.fromRGB(225, 228, 232),
    },
    ["Kimbie Dark"] = {
        Accent = Color3.fromRGB(165, 122, 76), WindowBg = Color3.fromRGB(34, 26, 15), WindowBorder = Color3.fromRGB(94, 69, 43), TitleBarLine = Color3.fromRGB(81, 65, 44), RailLine = Color3.fromRGB(81, 65, 44),
        Title = Color3.fromRGB(211, 175, 134), SubText = Color3.fromRGB(165, 122, 76), TabText = Color3.fromRGB(211, 175, 134), TabTextActive = Color3.fromRGB(211, 175, 134), TabHighlight = Color3.fromRGB(124, 80, 33),
        Element = Color3.fromRGB(81, 65, 44), ElementBorder = Color3.fromRGB(94, 69, 43), Text = Color3.fromRGB(211, 175, 134), ToggleSlider = Color3.fromRGB(165, 122, 76), ToggleKnobOn = Color3.fromRGB(81, 65, 44),
        Control = Color3.fromRGB(81, 65, 44), OverlayBg = Color3.fromRGB(81, 65, 44), OverlayBorder = Color3.fromRGB(94, 69, 43),
    },
    ["Monokai Classic"] = {
        Accent = Color3.fromRGB(117, 113, 94), WindowBg = Color3.fromRGB(39, 40, 34), WindowBorder = Color3.fromRGB(30, 31, 28), TitleBarLine = Color3.fromRGB(30, 31, 28), RailLine = Color3.fromRGB(30, 31, 28),
        Title = Color3.fromRGB(248, 248, 242), SubText = Color3.fromRGB(136, 132, 111), TabText = Color3.fromRGB(248, 248, 242), TabTextActive = Color3.fromRGB(248, 248, 242), TabHighlight = Color3.fromRGB(62, 61, 50),
        Element = Color3.fromRGB(65, 67, 57), ElementBorder = Color3.fromRGB(117, 113, 94), Text = Color3.fromRGB(248, 248, 242), ToggleSlider = Color3.fromRGB(117, 113, 94), ToggleKnobOn = Color3.fromRGB(39, 40, 34),
        Control = Color3.fromRGB(65, 67, 57), OverlayBg = Color3.fromRGB(30, 31, 28), OverlayBorder = Color3.fromRGB(117, 113, 94),
    },
    ["Monokai Dimmed"] = {
        Accent = Color3.fromRGB(54, 85, 181), WindowBg = Color3.fromRGB(30, 30, 30), WindowBorder = Color3.fromRGB(48, 48, 48), TitleBarLine = Color3.fromRGB(48, 48, 48), RailLine = Color3.fromRGB(48, 48, 48),
        Title = Color3.fromRGB(197, 200, 198), SubText = Color3.fromRGB(154, 155, 153), TabText = Color3.fromRGB(216, 216, 216), TabTextActive = Color3.fromRGB(197, 200, 198), TabHighlight = Color3.fromRGB(68, 68, 68),
        Element = Color3.fromRGB(82, 82, 82), ElementBorder = Color3.fromRGB(80, 80, 80), Text = Color3.fromRGB(197, 200, 198), ToggleSlider = Color3.fromRGB(54, 85, 181), ToggleKnobOn = Color3.fromRGB(82, 82, 82),
        Control = Color3.fromRGB(82, 82, 82), OverlayBg = Color3.fromRGB(82, 82, 82), OverlayBorder = Color3.fromRGB(80, 80, 80),
    },
    ["Monokai Vibrant"] = {
        Accent = Color3.fromRGB(82, 139, 255), WindowBg = Color3.fromRGB(22, 23, 29), WindowBorder = Color3.fromRGB(24, 26, 31), TitleBarLine = Color3.fromRGB(24, 26, 31), RailLine = Color3.fromRGB(24, 26, 31),
        Title = Color3.fromRGB(248, 248, 240), SubText = Color3.fromRGB(92, 99, 112), TabText = Color3.fromRGB(248, 248, 240), TabTextActive = Color3.fromRGB(248, 248, 240), TabHighlight = Color3.fromRGB(41, 45, 53),
        Element = Color3.fromRGB(29, 31, 35), ElementBorder = Color3.fromRGB(24, 26, 17), Text = Color3.fromRGB(248, 248, 240), ToggleSlider = Color3.fromRGB(82, 139, 255), ToggleKnobOn = Color3.fromRGB(22, 23, 29),
        Control = Color3.fromRGB(29, 31, 35), OverlayBg = Color3.fromRGB(33, 37, 43), OverlayBorder = Color3.fromRGB(24, 26, 17),
    },
    ["Monokai"] = {
        Accent = Color3.fromRGB(249, 38, 114), WindowBg = Color3.fromRGB(39, 40, 34), WindowBorder = Color3.fromRGB(65, 67, 57), TitleBarLine = Color3.fromRGB(65, 67, 57), RailLine = Color3.fromRGB(65, 67, 57),
        Title = Color3.fromRGB(248, 248, 242), SubText = Color3.fromRGB(136, 132, 111), TabText = Color3.fromRGB(248, 248, 242), TabTextActive = Color3.fromRGB(248, 248, 242), TabHighlight = Color3.fromRGB(62, 61, 50),
        Element = Color3.fromRGB(65, 67, 57), ElementBorder = Color3.fromRGB(117, 113, 94), Text = Color3.fromRGB(248, 248, 242), ToggleSlider = Color3.fromRGB(249, 38, 114), ToggleKnobOn = Color3.fromRGB(65, 67, 57),
        Control = Color3.fromRGB(65, 67, 57), OverlayBg = Color3.fromRGB(30, 31, 28), OverlayBorder = Color3.fromRGB(117, 113, 94),
    },
    ["Quiet Light"] = {
        Accent = Color3.fromRGB(151, 105, 220), WindowBg = Color3.fromRGB(245, 245, 245), WindowBorder = Color3.fromRGB(196, 183, 215), TitleBarLine = Color3.fromRGB(196, 183, 215), RailLine = Color3.fromRGB(196, 183, 215),
        Title = Color3.fromRGB(51, 51, 51), SubText = Color3.fromRGB(109, 112, 91), TabText = Color3.fromRGB(112, 86, 151), TabTextActive = Color3.fromRGB(51, 51, 51), TabHighlight = Color3.fromRGB(224, 224, 224),
        Element = Color3.fromRGB(242, 242, 242), ElementBorder = Color3.fromRGB(173, 175, 183), Text = Color3.fromRGB(51, 51, 51), ToggleSlider = Color3.fromRGB(112, 86, 151), ToggleKnobOn = Color3.fromRGB(245, 245, 245),
        Control = Color3.fromRGB(245, 245, 245), OverlayBg = Color3.fromRGB(245, 245, 245), OverlayBorder = Color3.fromRGB(173, 175, 183),
    },
    ["Solarized Dark"] = {
        Accent = Color3.fromRGB(42, 161, 152), WindowBg = Color3.fromRGB(0, 43, 54), WindowBorder = Color3.fromRGB(7, 54, 66), TitleBarLine = Color3.fromRGB(42, 161, 152), RailLine = Color3.fromRGB(42, 161, 152),
        Title = Color3.fromRGB(131, 148, 150), SubText = Color3.fromRGB(88, 110, 117), TabText = Color3.fromRGB(131, 148, 150), TabTextActive = Color3.fromRGB(131, 148, 150), TabHighlight = Color3.fromRGB(0, 68, 84),
        Element = Color3.fromRGB(0, 56, 71), ElementBorder = Color3.fromRGB(42, 161, 152), Text = Color3.fromRGB(131, 148, 150), ToggleSlider = Color3.fromRGB(42, 161, 152), ToggleKnobOn = Color3.fromRGB(0, 43, 54),
        Control = Color3.fromRGB(0, 33, 43), OverlayBg = Color3.fromRGB(0, 33, 43), OverlayBorder = Color3.fromRGB(42, 161, 152),
    },
    ["Solarized Light"] = {
        Accent = Color3.fromRGB(181, 137, 0), WindowBg = Color3.fromRGB(253, 246, 227), WindowBorder = Color3.fromRGB(221, 214, 193), TitleBarLine = Color3.fromRGB(221, 214, 193), RailLine = Color3.fromRGB(221, 214, 193),
        Title = Color3.fromRGB(101, 123, 131), SubText = Color3.fromRGB(147, 161, 161), TabText = Color3.fromRGB(101, 123, 131), TabTextActive = Color3.fromRGB(101, 123, 131), TabHighlight = Color3.fromRGB(223, 202, 136),
        Element = Color3.fromRGB(238, 232, 213), ElementBorder = Color3.fromRGB(211, 175, 134), Text = Color3.fromRGB(101, 123, 131), ToggleSlider = Color3.fromRGB(181, 137, 0), ToggleKnobOn = Color3.fromRGB(253, 246, 227),
        Control = Color3.fromRGB(238, 232, 213), OverlayBg = Color3.fromRGB(238, 232, 213), OverlayBorder = Color3.fromRGB(211, 175, 134),
    },
    ["Tomorrow Night Blue"] = {
        Accent = Color3.fromRGB(187, 218, 255), WindowBg = Color3.fromRGB(0, 36, 81), WindowBorder = Color3.fromRGB(64, 79, 125), TitleBarLine = Color3.fromRGB(64, 79, 125), RailLine = Color3.fromRGB(64, 79, 125),
        Title = Color3.fromRGB(255, 255, 255), SubText = Color3.fromRGB(114, 133, 183), TabText = Color3.fromRGB(255, 255, 255), TabTextActive = Color3.fromRGB(255, 255, 255), TabHighlight = Color3.fromRGB(255, 255, 255),
        Element = Color3.fromRGB(0, 23, 51), ElementBorder = Color3.fromRGB(64, 79, 125), Text = Color3.fromRGB(255, 255, 255), ToggleSlider = Color3.fromRGB(187, 218, 255), ToggleKnobOn = Color3.fromRGB(0, 23, 51),
        Control = Color3.fromRGB(0, 23, 51), OverlayBg = Color3.fromRGB(0, 23, 51), OverlayBorder = Color3.fromRGB(64, 79, 125),
    },
    ["United GNOME"] = {
        Accent = Color3.fromRGB(72, 178, 88), WindowBg = Color3.fromRGB(30, 30, 30), WindowBorder = Color3.fromRGB(68, 68, 68), TitleBarLine = Color3.fromRGB(68, 68, 68), RailLine = Color3.fromRGB(68, 68, 68),
        Title = Color3.fromRGB(221, 221, 221), SubText = Color3.fromRGB(128, 128, 128), TabText = Color3.fromRGB(221, 221, 221), TabTextActive = Color3.fromRGB(221, 221, 221), TabHighlight = Color3.fromRGB(42, 45, 46),
        Element = Color3.fromRGB(36, 36, 36), ElementBorder = Color3.fromRGB(64, 64, 64), Text = Color3.fromRGB(221, 221, 221), ToggleSlider = Color3.fromRGB(72, 178, 88), ToggleKnobOn = Color3.fromRGB(30, 30, 30),
        Control = Color3.fromRGB(36, 36, 36), OverlayBg = Color3.fromRGB(36, 36, 36), OverlayBorder = Color3.fromRGB(64, 64, 64),
    },
    ["United Ubuntu"] = {
        Accent = Color3.fromRGB(72, 178, 88), WindowBg = Color3.fromRGB(30, 30, 30), WindowBorder = Color3.fromRGB(68, 68, 68), TitleBarLine = Color3.fromRGB(68, 68, 68), RailLine = Color3.fromRGB(68, 68, 68),
        Title = Color3.fromRGB(221, 221, 221), SubText = Color3.fromRGB(128, 128, 128), TabText = Color3.fromRGB(221, 221, 221), TabTextActive = Color3.fromRGB(221, 221, 221), TabHighlight = Color3.fromRGB(42, 45, 46),
        Element = Color3.fromRGB(36, 36, 36), ElementBorder = Color3.fromRGB(64, 64, 64), Text = Color3.fromRGB(221, 221, 221), ToggleSlider = Color3.fromRGB(72, 178, 88), ToggleKnobOn = Color3.fromRGB(30, 30, 30),
        Control = Color3.fromRGB(36, 36, 36), OverlayBg = Color3.fromRGB(36, 36, 36), OverlayBorder = Color3.fromRGB(64, 64, 64),
    },
    ["VS Dark"] = {
        Accent = Color3.fromRGB(0, 122, 204), WindowBg = Color3.fromRGB(30, 30, 30), WindowBorder = Color3.fromRGB(48, 48, 49), TitleBarLine = Color3.fromRGB(48, 48, 49), RailLine = Color3.fromRGB(48, 48, 49),
        Title = Color3.fromRGB(212, 212, 212), SubText = Color3.fromRGB(187, 187, 187), TabText = Color3.fromRGB(255, 255, 255), TabTextActive = Color3.fromRGB(212, 212, 212), TabHighlight = Color3.fromRGB(56, 59, 61),
        Element = Color3.fromRGB(34, 34, 34), ElementBorder = Color3.fromRGB(107, 107, 107), Text = Color3.fromRGB(212, 212, 212), ToggleSlider = Color3.fromRGB(0, 122, 204), ToggleKnobOn = Color3.fromRGB(34, 34, 34),
        Control = Color3.fromRGB(37, 37, 38), OverlayBg = Color3.fromRGB(37, 37, 38), OverlayBorder = Color3.fromRGB(69, 69, 69),
    },
    ["VS Light"] = {
        Accent = Color3.fromRGB(0, 122, 204), WindowBg = Color3.fromRGB(255, 255, 255), WindowBorder = Color3.fromRGB(145, 145, 145), TitleBarLine = Color3.fromRGB(212, 212, 212), RailLine = Color3.fromRGB(212, 212, 212),
        Title = Color3.fromRGB(0, 0, 0), SubText = Color3.fromRGB(111, 111, 111), TabText = Color3.fromRGB(51, 51, 51), TabTextActive = Color3.fromRGB(0, 0, 0), TabHighlight = Color3.fromRGB(232, 232, 232),
        Element = Color3.fromRGB(243, 243, 243), ElementBorder = Color3.fromRGB(206, 206, 206), Text = Color3.fromRGB(0, 0, 0), ToggleSlider = Color3.fromRGB(0, 122, 204), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(206, 206, 206),
    },
    ["VSC Dark High Contrast"] = {
        Accent = Color3.fromRGB(86, 156, 214), WindowBg = Color3.fromRGB(0, 0, 0), WindowBorder = Color3.fromRGB(255, 255, 255), TitleBarLine = Color3.fromRGB(255, 255, 255), RailLine = Color3.fromRGB(255, 255, 255),
        Title = Color3.fromRGB(255, 255, 255), SubText = Color3.fromRGB(157, 157, 157), TabText = Color3.fromRGB(255, 255, 255), TabTextActive = Color3.fromRGB(255, 255, 255), TabHighlight = Color3.fromRGB(56, 58, 73),
        Element = Color3.fromRGB(0, 0, 0), ElementBorder = Color3.fromRGB(255, 255, 255), Text = Color3.fromRGB(255, 255, 255), ToggleSlider = Color3.fromRGB(86, 156, 214), ToggleKnobOn = Color3.fromRGB(0, 0, 0),
        Control = Color3.fromRGB(0, 0, 0), OverlayBg = Color3.fromRGB(0, 0, 0), OverlayBorder = Color3.fromRGB(255, 255, 255),
    },
    ["VSC Dark Modern"] = {
        Accent = Color3.fromRGB(0, 120, 212), WindowBg = Color3.fromRGB(24, 24, 24), WindowBorder = Color3.fromRGB(43, 43, 43), TitleBarLine = Color3.fromRGB(43, 43, 43), RailLine = Color3.fromRGB(43, 43, 43),
        Title = Color3.fromRGB(204, 204, 204), SubText = Color3.fromRGB(157, 157, 157), TabText = Color3.fromRGB(255, 255, 255), TabTextActive = Color3.fromRGB(204, 204, 204), TabHighlight = Color3.fromRGB(60, 60, 60),
        Element = Color3.fromRGB(49, 49, 49), ElementBorder = Color3.fromRGB(60, 60, 60), Text = Color3.fromRGB(204, 204, 204), ToggleSlider = Color3.fromRGB(0, 120, 212), ToggleKnobOn = Color3.fromRGB(49, 49, 49),
        Control = Color3.fromRGB(49, 49, 49), OverlayBg = Color3.fromRGB(49, 49, 49), OverlayBorder = Color3.fromRGB(60, 60, 60),
    },
    ["VSC Dark+"] = {
        Accent = Color3.fromRGB(220, 220, 170), WindowBg = Color3.fromRGB(30, 30, 30), WindowBorder = Color3.fromRGB(68, 68, 68), TitleBarLine = Color3.fromRGB(68, 68, 68), RailLine = Color3.fromRGB(68, 68, 68),
        Title = Color3.fromRGB(212, 212, 212), SubText = Color3.fromRGB(128, 128, 128), TabText = Color3.fromRGB(204, 204, 204), TabTextActive = Color3.fromRGB(212, 212, 212), TabHighlight = Color3.fromRGB(42, 45, 46),
        Element = Color3.fromRGB(45, 45, 45), ElementBorder = Color3.fromRGB(64, 64, 64), Text = Color3.fromRGB(212, 212, 212), ToggleSlider = Color3.fromRGB(78, 201, 176), ToggleKnobOn = Color3.fromRGB(30, 30, 30),
        Control = Color3.fromRGB(45, 45, 45), OverlayBg = Color3.fromRGB(37, 37, 38), OverlayBorder = Color3.fromRGB(64, 64, 64),
    },
    ["VSC Light High Contrast"] = {
        Accent = Color3.fromRGB(94, 44, 188), WindowBg = Color3.fromRGB(255, 255, 255), WindowBorder = Color3.fromRGB(41, 41, 41), TitleBarLine = Color3.fromRGB(41, 41, 41), RailLine = Color3.fromRGB(41, 41, 41),
        Title = Color3.fromRGB(41, 41, 41), SubText = Color3.fromRGB(81, 81, 81), TabText = Color3.fromRGB(0, 0, 0), TabTextActive = Color3.fromRGB(41, 41, 41), TabHighlight = Color3.fromRGB(221, 221, 221),
        Element = Color3.fromRGB(255, 255, 255), ElementBorder = Color3.fromRGB(81, 81, 81), Text = Color3.fromRGB(41, 41, 41), ToggleSlider = Color3.fromRGB(15, 74, 133), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(81, 81, 81),
    },
    ["VSC Light Modern"] = {
        Accent = Color3.fromRGB(0, 95, 184), WindowBg = Color3.fromRGB(248, 248, 248), WindowBorder = Color3.fromRGB(229, 229, 229), TitleBarLine = Color3.fromRGB(229, 229, 229), RailLine = Color3.fromRGB(229, 229, 229),
        Title = Color3.fromRGB(59, 59, 59), SubText = Color3.fromRGB(97, 97, 97), TabText = Color3.fromRGB(31, 31, 31), TabTextActive = Color3.fromRGB(59, 59, 59), TabHighlight = Color3.fromRGB(242, 242, 242),
        Element = Color3.fromRGB(229, 229, 229), ElementBorder = Color3.fromRGB(206, 206, 206), Text = Color3.fromRGB(59, 59, 59), ToggleSlider = Color3.fromRGB(0, 95, 184), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(206, 206, 206),
    },
    ["VSC Light+"] = {
        Accent = Color3.fromRGB(121, 94, 38), WindowBg = Color3.fromRGB(255, 255, 255), WindowBorder = Color3.fromRGB(212, 212, 212), TitleBarLine = Color3.fromRGB(212, 212, 212), RailLine = Color3.fromRGB(212, 212, 212),
        Title = Color3.fromRGB(0, 0, 0), SubText = Color3.fromRGB(111, 111, 111), TabText = Color3.fromRGB(0, 0, 0), TabTextActive = Color3.fromRGB(0, 0, 0), TabHighlight = Color3.fromRGB(232, 232, 232),
        Element = Color3.fromRGB(243, 243, 243), ElementBorder = Color3.fromRGB(206, 206, 206), Text = Color3.fromRGB(0, 0, 0), ToggleSlider = Color3.fromRGB(121, 94, 38), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(206, 206, 206),
    },
    ["VSC Red"] = {
        Accent = Color3.fromRGB(204, 51, 51), WindowBg = Color3.fromRGB(88, 0, 0), WindowBorder = Color3.fromRGB(255, 102, 102), TitleBarLine = Color3.fromRGB(119, 34, 34), RailLine = Color3.fromRGB(119, 34, 34),
        Title = Color3.fromRGB(248, 248, 248), SubText = Color3.fromRGB(231, 192, 192), TabText = Color3.fromRGB(248, 248, 248), TabTextActive = Color3.fromRGB(248, 248, 248), TabHighlight = Color3.fromRGB(128, 0, 0),
        Element = Color3.fromRGB(88, 0, 0), ElementBorder = Color3.fromRGB(255, 102, 102), Text = Color3.fromRGB(248, 248, 248), ToggleSlider = Color3.fromRGB(204, 51, 51), ToggleKnobOn = Color3.fromRGB(48, 0, 0),
        Control = Color3.fromRGB(88, 0, 0), OverlayBg = Color3.fromRGB(88, 0, 0), OverlayBorder = Color3.fromRGB(34, 0, 0),
    },
    ["Viow Arabian Mix"] = {
        Accent = Color3.fromRGB(123, 54, 226), WindowBg = Color3.fromRGB(17, 14, 26), WindowBorder = Color3.fromRGB(68, 68, 68), TitleBarLine = Color3.fromRGB(68, 68, 68), RailLine = Color3.fromRGB(68, 68, 68),
        Title = Color3.fromRGB(164, 151, 181), SubText = Color3.fromRGB(96, 87, 111), TabText = Color3.fromRGB(204, 204, 204), TabTextActive = Color3.fromRGB(164, 151, 181), TabHighlight = Color3.fromRGB(42, 45, 46),
        Element = Color3.fromRGB(45, 45, 45), ElementBorder = Color3.fromRGB(64, 64, 64), Text = Color3.fromRGB(164, 151, 181), ToggleSlider = Color3.fromRGB(123, 54, 226), ToggleKnobOn = Color3.fromRGB(17, 14, 26),
        Control = Color3.fromRGB(45, 45, 45), OverlayBg = Color3.fromRGB(37, 37, 38), OverlayBorder = Color3.fromRGB(64, 64, 64),
    },
    ["Viow Arabian"] = {
        Accent = Color3.fromRGB(123, 54, 226), WindowBg = Color3.fromRGB(17, 14, 26), WindowBorder = Color3.fromRGB(68, 68, 68), TitleBarLine = Color3.fromRGB(68, 68, 68), RailLine = Color3.fromRGB(68, 68, 68),
        Title = Color3.fromRGB(164, 151, 181), SubText = Color3.fromRGB(96, 87, 111), TabText = Color3.fromRGB(204, 204, 204), TabTextActive = Color3.fromRGB(164, 151, 181), TabHighlight = Color3.fromRGB(42, 45, 46),
        Element = Color3.fromRGB(45, 45, 45), ElementBorder = Color3.fromRGB(64, 64, 64), Text = Color3.fromRGB(164, 151, 181), ToggleSlider = Color3.fromRGB(123, 54, 226), ToggleKnobOn = Color3.fromRGB(17, 14, 26),
        Control = Color3.fromRGB(45, 45, 45), OverlayBg = Color3.fromRGB(37, 37, 38), OverlayBorder = Color3.fromRGB(64, 64, 64),
    },
    ["Viow Darker"] = {
        Accent = Color3.fromRGB(22, 95, 179), WindowBg = Color3.fromRGB(33, 37, 43), WindowBorder = Color3.fromRGB(56, 56, 56), TitleBarLine = Color3.fromRGB(56, 56, 56), RailLine = Color3.fromRGB(56, 56, 56),
        Title = Color3.fromRGB(211, 208, 200), SubText = Color3.fromRGB(116, 115, 105), TabText = Color3.fromRGB(211, 208, 200), TabTextActive = Color3.fromRGB(211, 208, 200), TabHighlight = Color3.fromRGB(56, 56, 56),
        Element = Color3.fromRGB(45, 51, 60), ElementBorder = Color3.fromRGB(56, 56, 56), Text = Color3.fromRGB(211, 208, 200), ToggleSlider = Color3.fromRGB(22, 95, 179), ToggleKnobOn = Color3.fromRGB(33, 37, 43),
        Control = Color3.fromRGB(45, 51, 60), OverlayBg = Color3.fromRGB(30, 34, 40), OverlayBorder = Color3.fromRGB(56, 56, 56),
    },
    ["Viow Flat"] = {
        Accent = Color3.fromRGB(22, 95, 179), WindowBg = Color3.fromRGB(25, 28, 40), WindowBorder = Color3.fromRGB(25, 28, 40), TitleBarLine = Color3.fromRGB(25, 28, 40), RailLine = Color3.fromRGB(25, 28, 40),
        Title = Color3.fromRGB(211, 208, 200), SubText = Color3.fromRGB(116, 115, 105), TabText = Color3.fromRGB(211, 208, 200), TabTextActive = Color3.fromRGB(211, 208, 200), TabHighlight = Color3.fromRGB(70, 72, 112),
        Element = Color3.fromRGB(25, 28, 40), ElementBorder = Color3.fromRGB(25, 28, 40), Text = Color3.fromRGB(211, 208, 200), ToggleSlider = Color3.fromRGB(22, 95, 179), ToggleKnobOn = Color3.fromRGB(25, 28, 40),
        Control = Color3.fromRGB(25, 28, 40), OverlayBg = Color3.fromRGB(25, 28, 40), OverlayBorder = Color3.fromRGB(25, 28, 40),
    },
    ["Viow Light"] = {
        Accent = Color3.fromRGB(15, 150, 255), WindowBg = Color3.fromRGB(255, 255, 255), WindowBorder = Color3.fromRGB(212, 212, 212), TitleBarLine = Color3.fromRGB(212, 212, 212), RailLine = Color3.fromRGB(212, 212, 212),
        Title = Color3.fromRGB(87, 96, 108), SubText = Color3.fromRGB(111, 111, 111), TabText = Color3.fromRGB(142, 142, 142), TabTextActive = Color3.fromRGB(87, 96, 108), TabHighlight = Color3.fromRGB(232, 232, 232),
        Element = Color3.fromRGB(243, 243, 243), ElementBorder = Color3.fromRGB(206, 206, 206), Text = Color3.fromRGB(87, 96, 108), ToggleSlider = Color3.fromRGB(15, 150, 255), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(206, 206, 206),
    },
    ["Viow Mars"] = {
        Accent = Color3.fromRGB(227, 43, 0), WindowBg = Color3.fromRGB(19, 12, 15), WindowBorder = Color3.fromRGB(40, 25, 29), TitleBarLine = Color3.fromRGB(40, 25, 29), RailLine = Color3.fromRGB(40, 25, 29),
        Title = Color3.fromRGB(211, 208, 200), SubText = Color3.fromRGB(116, 115, 105), TabText = Color3.fromRGB(211, 208, 200), TabTextActive = Color3.fromRGB(211, 208, 200), TabHighlight = Color3.fromRGB(92, 27, 51),
        Element = Color3.fromRGB(50, 31, 39), ElementBorder = Color3.fromRGB(90, 13, 41), Text = Color3.fromRGB(211, 208, 200), ToggleSlider = Color3.fromRGB(227, 43, 0), ToggleKnobOn = Color3.fromRGB(19, 12, 15),
        Control = Color3.fromRGB(50, 31, 39), OverlayBg = Color3.fromRGB(39, 30, 34), OverlayBorder = Color3.fromRGB(90, 13, 41),
    },
    ["Viow Neon"] = {
        Accent = Color3.fromRGB(21, 145, 255), WindowBg = Color3.fromRGB(32, 36, 50), WindowBorder = Color3.fromRGB(25, 28, 40), TitleBarLine = Color3.fromRGB(25, 28, 40), RailLine = Color3.fromRGB(25, 28, 40),
        Title = Color3.fromRGB(211, 208, 200), SubText = Color3.fromRGB(116, 115, 105), TabText = Color3.fromRGB(211, 208, 200), TabTextActive = Color3.fromRGB(211, 208, 200), TabHighlight = Color3.fromRGB(27, 55, 92),
        Element = Color3.fromRGB(32, 36, 50), ElementBorder = Color3.fromRGB(13, 44, 90), Text = Color3.fromRGB(211, 208, 200), ToggleSlider = Color3.fromRGB(21, 145, 255), ToggleKnobOn = Color3.fromRGB(32, 36, 50),
        Control = Color3.fromRGB(32, 36, 50), OverlayBg = Color3.fromRGB(30, 34, 40), OverlayBorder = Color3.fromRGB(13, 44, 90),
    },
    ["Yaru Dark"] = {
        Accent = Color3.fromRGB(233, 84, 32), WindowBg = Color3.fromRGB(56, 56, 56), WindowBorder = Color3.fromRGB(68, 68, 68), TitleBarLine = Color3.fromRGB(68, 68, 68), RailLine = Color3.fromRGB(68, 68, 68),
        Title = Color3.fromRGB(255, 255, 255), SubText = Color3.fromRGB(128, 128, 128), TabText = Color3.fromRGB(255, 255, 255), TabTextActive = Color3.fromRGB(255, 255, 255), TabHighlight = Color3.fromRGB(87, 87, 87),
        Element = Color3.fromRGB(72, 72, 72), ElementBorder = Color3.fromRGB(64, 64, 64), Text = Color3.fromRGB(255, 255, 255), ToggleSlider = Color3.fromRGB(233, 84, 32), ToggleKnobOn = Color3.fromRGB(47, 47, 47),
        Control = Color3.fromRGB(72, 72, 72), OverlayBg = Color3.fromRGB(72, 72, 72), OverlayBorder = Color3.fromRGB(64, 64, 64),
    },
    ["Yaru"] = {
        Accent = Color3.fromRGB(233, 84, 32), WindowBg = Color3.fromRGB(237, 238, 240), WindowBorder = Color3.fromRGB(212, 212, 212), TitleBarLine = Color3.fromRGB(212, 212, 212), RailLine = Color3.fromRGB(212, 212, 212),
        Title = Color3.fromRGB(17, 17, 17), SubText = Color3.fromRGB(111, 111, 111), TabText = Color3.fromRGB(17, 17, 17), TabTextActive = Color3.fromRGB(17, 17, 17), TabHighlight = Color3.fromRGB(232, 232, 232),
        Element = Color3.fromRGB(255, 255, 255), ElementBorder = Color3.fromRGB(206, 206, 206), Text = Color3.fromRGB(17, 17, 17), ToggleSlider = Color3.fromRGB(233, 84, 32), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(255, 255, 255), OverlayBorder = Color3.fromRGB(206, 206, 206),
    },
    Light = {
        WindowBg = Color3.fromRGB(243, 243, 243), WindowBorder = Color3.fromRGB(200, 200, 200),
        TitleBarLine = Color3.fromRGB(205, 205, 205), RailLine = Color3.fromRGB(215, 215, 215),
        Title = Color3.fromRGB(25, 25, 25), Text = Color3.fromRGB(25, 25, 25), SubText = Color3.fromRGB(110, 110, 110),
        TabText = Color3.fromRGB(110, 110, 110), TabTextActive = Color3.fromRGB(20, 20, 20), TabHighlight = Color3.fromRGB(0, 0, 0),
        Element = Color3.fromRGB(0, 0, 0), ElementBorder = Color3.fromRGB(170, 170, 170),
        ToggleSlider = Color3.fromRGB(140, 140, 140), ToggleKnobOn = Color3.fromRGB(255, 255, 255),
        Control = Color3.fromRGB(255, 255, 255), OverlayBg = Color3.fromRGB(250, 250, 250), OverlayBorder = Color3.fromRGB(190, 190, 190),
    },
}
for k, v in pairs(Theme) do Palettes.Dark[k] = v end
local KeepThemes = { "Dark", "Darker", "Light", "Sakura", "Blood Red", "Midnight", "Emerald", "Aqua", "Amethyst", "Rose" }
do
    local keep = {}
    for _, n in ipairs(KeepThemes) do keep[n] = true end
    for n in pairs(Palettes) do if not keep[n] then Palettes[n] = nil end end
end
Fluent.Themes = {}
for _, n in ipairs(KeepThemes) do if Palettes[n] then Fluent.Themes[#Fluent.Themes + 1] = n end end

local TITLE_H = 42
local RAIL_W = 160

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function lerp(a, b, t) return a + (b - a) * t end
local function lerpColor(a, b, t) return Color3.new(lerp(a.R, b.R, t), lerp(a.G, b.G, t), lerp(a.B, b.B, t)) end
local function rgbToHsv(c)
    local r, g, b = c.R, c.G, c.B
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    local d = mx - mn
    local h, s, v = 0, (mx == 0 and 0 or d / mx), mx
    if d ~= 0 then
        if mx == r then h = ((g - b) / d) % 6
        elseif mx == g then h = (b - r) / d + 2
        else h = (r - g) / d + 4 end
        h = h / 6
    end
    return h, s, v
end

local KeyName = {
    [0x41]="A",[0x42]="B",[0x43]="C",[0x44]="D",[0x45]="E",[0x46]="F",[0x47]="G",[0x48]="H",[0x49]="I",[0x4A]="J",
    [0x4B]="K",[0x4C]="L",[0x4D]="M",[0x4E]="N",[0x4F]="O",[0x50]="P",[0x51]="Q",[0x52]="R",[0x53]="S",[0x54]="T",
    [0x55]="U",[0x56]="V",[0x57]="W",[0x58]="X",[0x59]="Y",[0x5A]="Z",
    [0x30]="0",[0x31]="1",[0x32]="2",[0x33]="3",[0x34]="4",[0x35]="5",[0x36]="6",[0x37]="7",[0x38]="8",[0x39]="9",
    [0x70]="F1",[0x71]="F2",[0x72]="F3",[0x73]="F4",[0x74]="F5",[0x75]="F6",[0x76]="F7",[0x77]="F8",[0x78]="F9",[0x79]="F10",[0x7A]="F11",[0x7B]="F12",
    [0x10]="Shift",[0x11]="Ctrl",[0x12]="Alt",[0x20]="Space",[0x09]="Tab",[0x1B]="Esc",
    [0x23]="End",[0x24]="Home",[0x2D]="Insert",[0x2E]="Delete",
    [0x25]="Left",[0x26]="Up",[0x27]="Right",[0x28]="Down",
    [0x01]="MB1",[0x02]="MB2",[0x05]="Mouse4",[0x06]="Mouse5",
}
local KeyAlias = {
    LeftControl = 0x11, RightControl = 0x11, Control = 0x11, Ctrl = 0x11,
    LeftShift = 0x10, RightShift = 0x10, Shift = 0x10,
    LeftAlt = 0x12, RightAlt = 0x12, Alt = 0x12,
    MB1 = 0x01, MB2 = 0x02, Mouse1 = 0x01, Mouse2 = 0x02,
    Return = 0x0D, Enter = 0x0D, Escape = 0x1B, Backspace = 0x08, Spacebar = 0x20,
}
local function resolveKey(v)
    if type(v) == "number" then return v, KeyName[v] or tostring(v) end
    if type(v) == "string" then
        if KeyAlias[v] then return KeyAlias[v], KeyName[KeyAlias[v]] or v end
        for vk, name in pairs(KeyName) do if name == v then return vk, name end end
    end
    return nil, "None"
end
local ScanList = {}
for vk in pairs(KeyName) do ScanList[#ScanList + 1] = vk end

local CharMap = {}
for vk = 0x41, 0x5A do CharMap[vk] = { string.char(vk + 32), string.char(vk) } end
do
    local d = { [0x30]={"0",")"},[0x31]={"1","!"},[0x32]={"2","@"},[0x33]={"3","#"},[0x34]={"4","$"},
                [0x35]={"5","%"},[0x36]={"6","^"},[0x37]={"7","&"},[0x38]={"8","*"},[0x39]={"9","("} }
    for vk, m in pairs(d) do CharMap[vk] = m end
    CharMap[0x20]={" "," "}; CharMap[0xBA]={";",":"}; CharMap[0xBB]={"=","+"}; CharMap[0xBC]={",","<"}
    CharMap[0xBD]={"-","_"}; CharMap[0xBE]={".",">"}; CharMap[0xBF]={"/","?"}; CharMap[0xC0]={"`","~"}
    CharMap[0xDB]={"[","{"}; CharMap[0xDC]={"\\","|"}; CharMap[0xDD]={"]","}"}; CharMap[0xDE]={"'","\""}
end
local CharScanList = {}
for vk in pairs(CharMap) do CharScanList[#CharScanList + 1] = vk end

local GlyphFonts = {}
local GLYPH_BASE = 28
Fluent.Fonts = { "Matcha" }

local Cache, Visible, CurTick = {}, {}, 0
local GCache = {}

local function eq(a, b)
    if a == b then return true end
    local ta = typeof(a)
    if ta ~= typeof(b) then return false end
    if ta == "Color3" then return a.R == b.R and a.G == b.G and a.B == b.B end
    if ta == "Vector2" then return a.X == b.X and a.Y == b.Y end
    return false
end

local Stats = { calls = 0, writes = 0, frames = 0, ms = 0, worst = 0, last = { calls = 0, writes = 0, ms = 0 } }
local function Draw(id, dtype, props)
    Stats.calls = Stats.calls + 1
    local c = Cache[id]
    if not c then c = { Obj = Drawing.new(dtype), P = {} }; Cache[id] = c end
    local obj, P = c.Obj, c.P
    local vis = props.Visible
    if vis == nil then vis = true end
    if P.Visible ~= vis then obj.Visible = vis; P.Visible = vis end
    if vis then
        for k, v in pairs(props) do
            if k ~= "Visible" and not eq(P[k], v) then obj[k] = v; P[k] = v; Stats.writes = Stats.writes + 1 end
        end
        Visible[id] = true
    else
        Visible[id] = nil
    end
    c.Tick = CurTick
    return obj
end

local SweepTick = 0
local function cleanup()
    for id in pairs(Visible) do
        local c = Cache[id]
        if c and c.Tick ~= CurTick and c.P.Visible then
            c.Obj.Visible = false; c.P.Visible = false; Visible[id] = nil
        end
    end
    if CurTick - SweepTick > 300 then
        SweepTick = CurTick
        for id, c in pairs(Cache) do
            if CurTick - (c.Tick or 0) > 900 then
                pcall(function() c.Obj:Remove() end)
                Cache[id] = nil; Visible[id] = nil
            end
        end
        for id, r in pairs(GCache) do
            if CurTick - (r.tick or 0) > 900 then GCache[id] = nil end
        end
    end
end

local RenderFade = 1

local FontName = nil
local BIG_TEXT = 18
local NativeFont = 1
local ShadowOn = true
local Compact = false
local TextBump = 1
local function D(normal, compact) if Compact then return compact end return normal end
local function uchars(s) return string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") end
local function glyphSet(color)
    local r, g, b = color.R, color.G, color.B
    if math.max(r, g, b) - math.min(r, g, b) > 0.07 then return nil end
    local l = (r + g + b) / 3
    local bg = Theme.WindowBg
    local bl = (bg.R + bg.G + bg.B) / 3
    if l >= bl then
        if bl > 0.97 then return nil end
        return 4, clamp((l - bl) / (1 - bl), 0, 1)
    end
    if bl < 0.03 then return nil end
    return 5, clamp((bl - l) / bl, 0, 1)
end
local function gWidth(str, size, F)
    local sc, w = size / GLYPH_BASE, 0
    for ch in uchars(str) do
        local g = F.g[ch]
        w = w + (g and g[1] or F.sp) * sc
    end
    return w
end
local Measure, MeasureCache, MeasureN = nil, {}, 0
local function nativeW(str, size)
    local w = MeasureCache[str]
    if not w then
        local ok, b = pcall(function()
            if not Measure then Measure = Drawing.new("Text"); Measure.Size = 13; Measure.Font = NativeFont; Measure.Visible = false end
            Measure.Text = str
            return Measure.TextBounds
        end)
        w = (ok and b and b.X and b.X > 0) and b.X or (#str * 13 * 0.52)
        if MeasureN > 3000 then MeasureCache, MeasureN = {}, 0 end
        MeasureCache[str] = w; MeasureN = MeasureN + 1
    end
    return w * size / 13
end
local function glyphText(id, str, x, y, size, F, set, a, z, center)
    local rec = GCache[id]
    if rec and rec.str == str and rec.x == x and rec.y == y and rec.size == size and rec.set == set
        and rec.a == a and rec.z == z and rec.F == F and rec.center == center then
        local ok = true
        for i = 1, rec.n do
            local c = Cache[rec.ids[i]]
            if not c or not c.P.Visible then ok = false; break end
            c.Tick = CurTick
        end
        if ok then rec.tick = CurTick; return end
    end
    local sc = size / GLYPH_BASE
    local left = center and (x - gWidth(str, size, F) / 2) or x
    local mid = (F.top + F.bot) / 2 * sc
    local top = math.floor((center and (y - mid) or (y + size / 2 - mid)) + 0.5)
    local ids = rec and rec.ids or {}
    local key = (set == 4) and "dw" or "dd"
    local n, cx = 0, left
    for ch in uchars(str) do
        local g = F.g[ch]
        if g then
            n = n + 1
            local gid = ids[n]
            if not gid then gid = id .. "#" .. n; ids[n] = gid end
            local data = g[key]
            if not data then data = base64decode(g[set]); g[key] = data end
            Draw(gid, "Image", { Data = data, Size = Vector2.new(g[2] * sc, F.h * sc),
                Position = Vector2.new(math.floor(cx + g[3] * sc + 0.5), top), Transparency = a, ZIndex = z })
            cx = cx + g[1] * sc
        else
            cx = cx + F.sp * sc
        end
    end
    GCache[id] = { str = str, x = x, y = y, size = size, set = set, a = a, z = z, F = F, center = center, ids = ids, n = n, tick = CurTick }
end
local function same(id, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10)
    local c = Cache[id]
    if not c or not c.P.Visible then return false end
    local k = c.K
    if k and k[1] == a1 and k[2] == a2 and k[3] == a3 and k[4] == a4 and k[5] == a5
        and k[6] == a6 and k[7] == a7 and k[8] == a8 and k[9] == a9 and k[10] == a10 then
        c.Tick = CurTick
        return true
    end
    return false
end
local function remember(id, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10)
    local c = Cache[id]
    if not c then return end
    local k = c.K
    if not k then k = {}; c.K = k end
    k[1], k[2], k[3], k[4], k[5], k[6], k[7], k[8], k[9], k[10] = a1, a2, a3, a4, a5, a6, a7, a8, a9, a10
end
local function rect(id, x, y, w, h, color, op, z, corner)
    local a = (op or 1) * RenderFade
    if same(id, x, y, w, h, color, a, z, corner, true) then return end
    Draw(id, "Square", { Filled = true, Color = color, Transparency = a, ZIndex = z or 1,
        Position = Vector2.new(x, y), Size = Vector2.new(w, h), Corner = corner or 0 })
    remember(id, x, y, w, h, color, a, z, corner, true)
end
local function outline(id, x, y, w, h, color, op, z, corner)
    local a = (op or 1) * RenderFade
    if same(id, x, y, w, h, color, a, z, corner, false) then return end
    Draw(id, "Square", { Filled = false, Color = color, Transparency = a, ZIndex = z or 1,
        Position = Vector2.new(x, y), Size = Vector2.new(w, h), Corner = corner or 0 })
    remember(id, x, y, w, h, color, a, z, corner, false)
end
local function text(id, str, x, y, size, color, z, center, op, font)
    str = tostring(str)
    if size <= 13 and font ~= 5 then size = size + TextBump end
    local F = not font and FontName and size >= BIG_TEXT and GlyphFonts[FontName]
    if F then
        local set, a = glyphSet(color)
        if set then
            return glyphText(id, str, x, y, size, F, set, a * (op or 1) * RenderFade, z or 1, center and true or false)
        end
    end
    local a = (op or 1) * RenderFade
    if same(id, str, x, y, size, color, a, z, center, font) then return end
    Draw(id, "Text", { Text = str, Size = size, Font = font or NativeFont, Color = color, Center = center or false,
        Transparency = a, ZIndex = z or 1, Position = Vector2.new(x, y), Outline = false })
    remember(id, str, x, y, size, color, a, z, center, font)
end
local function circle(id, cx, cy, r, color, op, z)
    local a = (op or 1) * RenderFade
    if same(id, cx, cy, r, color, a, z) then return end
    Draw(id, "Circle", { Filled = true, Color = color, Transparency = a, ZIndex = z or 1,
        Position = Vector2.new(cx, cy), Radius = r, NumSides = 32 })
    remember(id, cx, cy, r, color, a, z)
end
local function line(id, x1, y1, x2, y2, color, op, z)
    local a = (op or 1) * RenderFade
    if same(id, x1, y1, x2, y2, color, a, z) then return end
    Draw(id, "Line", { Color = color, Transparency = a, ZIndex = z or 1,
        From = Vector2.new(x1, y1), To = Vector2.new(x2, y2), Thickness = 1 })
    remember(id, x1, y1, x2, y2, color, a, z)
end
local function image(id, data, x, y, w, h, op, z, rounding)
    local a = (op or 1) * RenderFade
    if same(id, data, x, y, w, h, a, z, rounding) then return end
    Draw(id, "Image", { Data = data, Size = Vector2.new(w, h), Position = Vector2.new(x, y),
        Transparency = a, ZIndex = z or 1, Rounding = rounding or 0 })
    remember(id, data, x, y, w, h, a, z, rounding)
end

local function textW(str, size)
    str = tostring(str)
    if size <= 13 then size = size + TextBump end
    local F = FontName and size >= BIG_TEXT and GlyphFonts[FontName]
    if F then return gWidth(str, size, F) end
    return nativeW(str, size)
end
local function fieldLayout(buf, caret, sel, size, maxW, showCaret)
    buf = buf or ""
    local n = #buf
    caret = math.max(0, math.min(caret or n, n))
    local startI = 1
    if textW(buf, size) > maxW then
        while startI < caret and textW(buf:sub(startI, caret), size) > maxW do startI = startI + 1 end
    end
    local endI = n
    while endI > caret and textW(buf:sub(startI, endI), size) > maxW do endI = endI - 1 end
    local vis = buf:sub(startI, endI)
    local selX, selW = 0, 0
    local hasSel = sel and sel ~= caret
    if hasSel then
        local lo, hi = math.min(sel, caret), math.max(sel, caret)
        local vlo = math.max(lo, startI - 1)
        local vhi = math.min(hi, endI)
        if vhi > vlo then
            selX = textW(buf:sub(startI, vlo), size)
            selW = textW(buf:sub(vlo + 1, vhi), size)
        end
    end
    if showCaret and not hasSel then
        local cp = caret - startI + 1
        vis = vis:sub(1, cp) .. "|" .. vis:sub(cp + 1)
    end
    return vis, selX, selW, startI
end
local function caretFromClick(buf, startX, clickX, size)
    local rel = clickX - startX
    if rel <= 0 then return 0 end
    local c = 0
    while c < #buf and textW(buf:sub(1, c + 1), size) < rel do c = c + 1 end
    return c
end
local wordBound

local function wrapText(str, size, maxW)
    local out = {}
    for seg in (tostring(str or "") .. "\n"):gmatch("(.-)\n") do
        if seg == "" then
            out[#out + 1] = ""
        else
            local cur = ""
            for word in seg:gmatch("%S+") do
                local cand = (cur == "") and word or (cur .. " " .. word)
                if cur == "" or textW(cand, size) <= maxW then cur = cand
                else out[#out + 1] = cur; cur = word end
            end
            out[#out + 1] = cur
        end
    end
    while #out > 1 and out[#out] == "" do out[#out] = nil end
    if #out == 0 then out[1] = "" end
    return out
end

local function newSpring(v, speed) return { v = v, goal = v, speed = speed or 16 } end
local AnimActive = false
local function springStep(s, dt)
    local d = s.goal - s.v
    if math.abs(d)<0.012 then s.v=s.goal return s.v end
    AnimActive=true
    s.v = s.v + d * (1 - math.exp(-s.speed * 2.5 * dt))
    return s.v
end

local Input = { mx = 0, my = 0, down = false, prevDown = false, clicked = false, rdown = false, prevR = false, rclicked = false, keys = {} }
local function inBounds(x, y, w, h)
    return Input.mx >= x and Input.mx <= x + w and Input.my >= y and Input.my <= y + h
end
-- Keep short presses that begin and end between two drawing frames.
local pointer={mode=1,queue={}}
local function coords()
 local a,b,c,d
 pcall(function() local v=UIS:GetMouseLocation() a,b=v.X,v.Y end)
 if pointer.mode==1 and a and b then return a,b end
 pcall(function() c,d=Mouse.X,Mouse.Y end)
 if pointer.mode==2 and c and d then return c,d end
 if a and b then return a,b end
 return c or 0,d or 0
end
local function eventDown()
 if not H.Running or not isrbxactive() then return end
 local x,y=coords()
 if #pointer.queue<8 then table.insert(pointer.queue,{x=x,y=y,at=tick()}) end
 pointer.held=true
end
local function eventUp() pointer.held=false end
local function wire(getSignal,callback)
 local ok,link=pcall(function() return getSignal():Connect(callback) end)
 if ok and link then connections[#connections+1]=link return true end
end
local function attachEvents()
 local function left(io) return io.UserInputType==Enum.UserInputType.MouseButton1 end
 local up=wire(function()return UIS.InputEnded end,function(io) if left(io) then eventUp() end end)
 if up and wire(function()return UIS.InputBegan end,function(io) if left(io) then eventDown() end end) then return end
 if wire(function()return Mouse.Button1Up end,eventUp) then wire(function()return Mouse.Button1Down end,eventDown) end
end
attachEvents()
local function pollInput()
    local switch=iskeypressed(0x77)
    if switch and not pointer.switch then
     pointer.mode=3-pointer.mode
     UI:Notify({Title="Cursor",Content=pointer.mode==1 and "Screen coordinates" or "Game mouse coordinates",Duration=2})
    end
    pointer.switch=switch
    Input.mx, Input.my=coords()
    local e=table.remove(pointer.queue,1)
    if e and tick()-e.at>0.5 then e=nil end
    local held=ismouse1pressed() or pressed(function()return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)end)
    if held then pointer.seen=true end
    if not held and pointer.seen then pointer.held=false pointer.seen=false end
    local keyboard=iskeypressed(0x78)
    Input.down=held or pointer.held==true or keyboard or e~=nil
    Input.clicked=Input.down and not Input.prevDown
    if e and (not Input.prevDown or pointer.pulse) then
     Input.clicked=true Input.mx,Input.my=e.x,e.y
    end
    pointer.pulse=e~=nil and not pointer.held
    if Input.clicked then H.menuUntil=tick()+0.035 end
    local okR, r2 = pcall(function() return ismouse2pressed and ismouse2pressed() or false end)
    Input.rdown = okR and r2 or false
    Input.rclicked = Input.rdown and not Input.prevR
    Input.prevR = Input.rdown
end
local function keyEdge(vk)
    local k = Input.keys[vk]
    if not k then k = { held = false }; Input.keys[vk] = k end
    local p = iskeypressed(vk)
    local click = p and not k.held
    k.held = p
    return click
end

local State = {
    Win = { x = 100, y = 100, w = 580, h = 460 },
    Drag = false, DragOff = Vector2.new(0, 0),
    ActiveTab = 1,
    MenuKey = 0x23, MenuKeyName = "End",
    Minimized = false, Resizing = false, MinW = 470, MinH = 380,
    BubblePos = { x = 60, y = 60 }, BubbleDrag = false, BubbleOff = Vector2.new(0, 0), BubbleMoved = false,
    MinNotified = false,
    Overlay = nil,
    KBListening = nil,
    Focused = nil,
    Dialog = nil,
    Vw = 1920, Vh = 1080,
    LastTime = nil,
    Running = false, Token = nil,
}
local Tabs = {}
local AllKeybinds = {}
State.TabCurtain = newSpring(0, 16)
State.IndOff = newSpring(0, 18)
State.IndH = newSpring(16, 22)
State.ContentSlide = newSpring(0, 16)
State.IndInit = false

local function center()
    local w, h = State.Win.w, State.Win.h
    pcall(function()
        local vp = game:GetService("Workspace").CurrentCamera.ViewportSize
        State.Win.x = math.floor((vp.X - w) / 2)
        State.Win.y = math.floor((vp.Y - h) / 2)
    end)
end

local function getViewport()
    local vw, vh = 1920, 1080
    pcall(function()
        local v = game:GetService("Workspace").CurrentCamera.ViewportSize
        vw, vh = v.X, v.Y
    end)
    return vw, vh
end

local Notifs = {}
local NotifId = 0
local Options = {}

local IconCache = {}
local BuiltinIcons = {
    ["chevron-right"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAACXBIWXMAAAsTAAALEwEAmpwYAAAAyklEQVRoge3YMQrCUBCE4XdAG4liocePp1AYmwdpEizcmXFgA9su/0cSQt4AMJLHHtAAd0AD3AENcAc0wB3wD4ATgOecJRGwYrteAG7JADmiYskyoy2IqkWXHcQbwCMFYENUL5QjGEulCNatlSFYABmCCZAg2AA6QgEY86O297E7pwCOEGsD+hH6PteDl/hesT86ng2gxzMBkngWQBbPAEjjqwHy+EqAJb4KEP9TH3+sEn+wFX+0aB17QAPcAQ1wBzTAHdAAd8CvgA8RCnlMyKlwJgAAAABJRU5ErkJggg==",
    ["maximize-2"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAACXBIWXMAAAsTAAALEwEAmpwYAAABFElEQVRoge3YQQrCQAyF4TmgGynShafpXdtTtPBE6GKoNZOJdvICUwjoQvk/LU4wAUiRxz2gA7wDIgJuABbUXxuAiQEwG+JzRGgAGADWW4gGUJoHgDUqoBRPDTiL36IAvsU/IwCk+MQOKMVTAzTxtABtPCWgJp4OUBtPBRhO4t/Px8Lr8t1p9gQclzhNfMp2p2V/TAHQxhenJSD/JId/vW9LwCXjHtAB3gFMgLv0c8cOGA+H1MeB0xIgHhyKeHeAeHQr4tf9dnIDiMtTNpbFjAZAEW8F0MRbAFTxtQC6+BoAZbwWQBuvBdDGawG08bUAunjLNyBdTbfQKwBoucRJgLP/5EMBJiOC5hYKNe4BHeAd8CvgBYhISSfAWL9BAAAAAElFTkSuQmCC",
    ["minimize-2"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAACXBIWXMAAAsTAAALEwEAmpwYAAABFklEQVRoge3ZQQqDMBSEYQ/opkhx0dP0rukpFKYbpSCavLygM48ayE7K/0kKSewAdJEnPeAGsAP+AfAA8FlmHw0wApjwG4kJ6HNv0hBPB6RciCF+WpYTDbAdR889d+JnAK+959UAVfFqgOp4JYArXgXgjlcANMWzAc3xbEBzPBvQHK8CcMerAEoju3eKAEBu73QlYI4OeDsRMkvolEkPuAHsgDMB6xm2dszLH5YOSIbYHCI0AAoA7xKSAZTm3n4+DKAULw04OkmFAOSOgfKA0hlWGmA5gMsCrLcHkoCaqw85QO29jRTAc+kkAxgOPi6MhR+r+YBxKmC7ibPEd45PSJcArPG0WXqTAzvQAwg16QE3gB3QCvgCjDdJJ5ckcsoAAAAASUVORK5CYII=",
    ["minus"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAACXBIWXMAAAsTAAALEwEAmpwYAAAAeElEQVRoge3SwQkAIAzFUAd0/wl0ju9FJxCMSgo9Nw9akpSXFw8QQAcIoAME0AEC6AABdIAAOkAAHSCADhBABwigA04AapKe89Pn7W1AA+LXNAE/vNDViwcIoAME0AEC6AABdIAAOkAAHSCADhBABwigAwTQAbuAAbr2YnYirxs7AAAAAElFTkSuQmCC",
    ["x"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAACXBIWXMAAAsTAAALEwEAmpwYAAABE0lEQVRoge3YQQ6CMBCFYQ7IxiBhocfHU6AZYtJGQ1qF9r0ZmgxJt+3/oQVtJyJdy8M8wAHWAQ6wDnCAdYADrAM0Ab2IPMIYCDGXr/l7BmCWz7WIyASMn8Kc8ZrZACRiG08DDImFahGp+CV8neCA97gmFnyKyL0gfszMdTsyT8ldQyAg8aWAWgQsvgZQioDG1wKOIuDxCMBeBCUeBfiHoMUjATnEK8RS4tGAHIIWzwBExPaux08DGs8CjD8AJW9sVUBqw6Y29ikBqfjcJoYhmPFxwyJ/AFIAe57zNIRGPBWhFU9DaMZTENrxcIRFPBRxZMHm/9Q3f6zS/MFW80eLpxzmAQ6wDnCAdYADrAMcYB1QC1gBr5L98glpr/cAAAAASUVORK5CYII=",
}
for k, v in pairs(BuiltinIcons) do
    local ok, d = pcall(base64decode, v)
    if ok and type(d) == "string" and #d > 0 then IconCache[k] = d end
end
local CACHE_DIR = "fluent_cache"
local MAX_DOWNLOAD = 400000
local function cachePath(kind, name)
    local s = tostring(name):gsub("[^%w%-]", "_")
    if #s > 80 then s = s:sub(1, 40) .. "_" .. #s .. "_" .. s:sub(-30) end
    return CACHE_DIR .. "/" .. kind .. "_" .. s .. ".txt"
end
local function cacheRead(kind, name)
    local ok, s = pcall(readfile, cachePath(kind, name))
    if ok and type(s) == "string" and #s > 0 then
        local okd, d = pcall(base64decode, s)
        if okd and type(d) == "string" and #d > 32 then return d end
    end
end
local B64Chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64encode(data)
    local out, n = {}, 0
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local v = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(v / 262144) % 64 + 1
        local c2 = math.floor(v / 4096) % 64 + 1
        local c3 = math.floor(v / 64) % 64 + 1
        local c4 = v % 64 + 1
        n = n + 1
        out[n] = B64Chars:sub(c1, c1) .. B64Chars:sub(c2, c2)
            .. (b and B64Chars:sub(c3, c3) or "=") .. (c and B64Chars:sub(c4, c4) or "=")
    end
    return table.concat(out)
end
local function cacheWrite(kind, name, data)
    if #data > 300000 then return end
    pcall(makefolder, CACHE_DIR)
    if #data <= 30000 then
        pcall(function() writefile(cachePath(kind, name), b64encode(data)) end)
        return
    end
    task.spawn(function()
        local parts = {}
        for i = 1, #data, 3000 do
            parts[#parts + 1] = b64encode(data:sub(i, i + 2999))
            task.wait()
        end
        pcall(function() writefile(cachePath(kind, name), table.concat(parts)) end)
    end)
end
local PhosphorWeights = { thin = true, light = true, bold = true, fill = true, duotone = true }
local function iconUrl(name)
    if name:sub(1, 7) == "http://" or name:sub(1, 8) == "https://" or name:sub(1, 5) == "data:" then
        return name
    end
    if name:sub(1, 9) == "phosphor-" then
        local n = name:sub(10)
        local weight = n:match("%-([a-z]+)$")
        if not (weight and PhosphorWeights[weight]) then weight = "regular" end
        return "https://images.weserv.nl/?url=cdn.jsdelivr.net/npm/@phosphor-icons/core/assets/" .. weight .. "/" .. n .. ".svg&w=48&h=48&output=png&filt=negate"
    end
    return "https://images.weserv.nl/?url=cdn.jsdelivr.net/npm/lucide-static@latest/icons/" .. name .. ".svg&w=48&h=48&output=png&filt=negate"
end
local function loadIcon(name, cb)
    if not name or name == "" then return end
    local cached = IconCache[name]
    if type(cached) == "string" then cb(cached); return end
    local disk = cacheRead("icon", name)
    if disk then IconCache[name] = disk; cb(disk); return end
    task.spawn(function()
        task.wait()
        local hit = IconCache[name]
        if type(hit) == "string" then cb(hit); return end
        local ok, data = pcall(function() return offline(iconUrl(name)) end)
        if ok and type(data) == "string" and #data > 0 and #data <= MAX_DOWNLOAD then
            IconCache[name] = data
            cacheWrite("icon", name, data)
            cb(data)
        end
    end)
end

local TitleIconNames = { min = "minus", max = "maximize-2", restore = "minimize-2", close = "x" }
local TitleIcons = {}
for key, name in pairs(TitleIconNames) do
    loadIcon(name, function(data) TitleIcons[key] = data end)
end

local B64Lookup = {}
do
    local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    for i = 1, #chars do B64Lookup[chars:byte(i)] = i - 1 end
end
local function b64decode(data)
    local out, n, bits, nbits = {}, 0, 0, 0
    for i = 1, #data do
        local v = B64Lookup[data:byte(i)]
        if v then
            bits = bits * 64 + v
            nbits = nbits + 6
            if nbits >= 8 then
                nbits = nbits - 8
                n = n + 1
                out[n] = string.char(math.floor(bits / 2 ^ nbits) % 256)
                bits = bits % 2 ^ nbits
            end
        end
    end
    return table.concat(out)
end

local MapCache = {}
local BuiltinMaps = {
    sat = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAQAAABpN6lAAAAThklEQVR42s1d244buREtdowgCIL8/48ln5A8LLBBdm3PjKRm5YFk1TlVxZa83sDrsfomzbTOrci+N1XpP/Tn/JFrb/1Tl2//p/Jb/xW/eTz/y7qZUxr7cLzWUEWli0qXU0455S43eZdf5Sf5h4hcEpC+Ttv9aJP2be/aMqk+pWmKxz7k1/iRoxPwBf0hd7nLu7zJZ/mP/Ev+uSNAd3D12gH6AvgEU64hF4AP3So9YXdt2vr8Odt5nPKQh9zlJh/yLl/kF/lZ/i0/VQSoQ9dLP1TwNHwqvK/VlGS4UeEAuS+1XXNterDmXmJOOfuj3du93Y8PeZc3+SL/lZ/lZ/k1EmDgdQMcAWhJGpOi7qWtqWWrtAPvSjYXAGw/vTfT/QDwstS/y62/t/fjTT7LL/KLfJY3JkD34COgQl94K4NVla29pUz1sYBH2Gb3jup31r679QG+3ORD3vrX44t8li/yVW6BgAp8Ze31dTV+TvHTEbA6NTSUEnzfAO+l6ftQXkn7Lmd/tPN4yF0ecpOb3ORd3uVr/3p8lTf5kDsSoLkWGEhl6JqL3tQ/ApaguBY2l1DLjwEe4B8rBAx8wB76m/pD+8Pr/tnv7XHcrQC+y5u89ffjQ25yEgEx1ZXCEbr6u1pqr+rvjk+kBkyoGTukx6QD+ANd0I+lP6p/SpfeV+WfAej3dj8WAR/yITe9yQMJ0NycaSyLiglnfUn/MEeghwsUfSCK5u+g/eFghw9c89XY9UlEoX4/23k8oADejpt8zJ9bvx8P6TUBGquAYjFcLlByAOuvUPh8ml1gL3G9nQw1Mkz57tOrnZ/Fr1Pl730Wv1Me/dEexyDgLrf+cYxKcJe7PJQJQMO7+tHmKjVcDfoHtd0HDlQSaDm0g/W7XIE/lvmt8PXe+nGOAti98/PoowLc5TZdsAg4awcowicimAZu4MZvaeNpJR+A+YEMcIC4+gA/gdfDoatBd/Wt87P6f/1x3JfyepfRKpzanQCt7B+ImFZ3D7gDnJAANwGXwviC5S+Yf8H3/B+W/WOVv344CadF4DEbwfsogtMFg4zH+NyhBQFe3iJ8rOkVZPXPpHKnSXlT2yIgVuwyfMu8MnhwwCnd9e8rAGe/jxowKXjIXR+zieyaCCjGDn9FQBU9QKk31Q0wUkBuUCbAx+6IBb93igCCN/P3PvRfDeDZzzYj0B/HA8aDnFM6ERB1p3GCjzqHeSNj1X1NphfOfhgH1U19094KX1cyf+/nKoLdInCccncKdDSKpw4C9JkDED7BVfV3GTTrrll7/1QNHH1A6nfI/9ReDwe/QnBOCh7HbAYRej+PxwxIly5dpSbAmjV0AXvBA+AOqHRXgs7aGwFeARy49hSCwxpADoA74OhyTh88VhUYFPTH8ZBTHrrS3ysHKPX8yQURPmnuy1h3pIByP6BrQQADFze/Hkv7Cd+1t+Gq/8MHpreenvyZ/1O7aEFA1h+GDp8AV7CJgukJgYqvVPaQAGEXdKNkwp+5JxKG/WcIzt4N6KDgMfsDM/k6zD8cICUBu2GEfwUb0x88AI3gNQHC8J0ECwA54JxD1PqButtwfF5Fux47ArL+nvnVmycfLFJC7mE4dZ/5LwnAAAzQIwTC8FfxMwcM+48KcPQE+Jzqn6b+sP+wdSRglb6CilnfryADSYpEOOxAwwzCAF3qP40PJKyhOWAScU4iTH8168PSTjSIfOq+masbKpwEgk8+IKXJ/An2igJo79DNBX3Om/05AgDc2oAeqgD6wbPf+9HZAZsAOHSb8nc1wkcKDLKIogc0lD6HXUzN6i/W+ZGOHkD4FoKze2/gVAQ/s2/NnxowJmAHnaE6/AbwnQKYYg8MQmxqRwCYXnu3IEAFGA4Qgz+2AnpH1ceUrh6Cq991tAAhAnxgKUCviZhkbCmYqkMAGDzAFix7QiFYynsEtg4YQbCyN+cYvErX0QLsIsCwhewuAT5mPlMAcEvwKqh7gL2Sv5Z0cfMn+IMCXUE4bclp1WEpv/K/4GwcQEUuEoGvsBS0FyQmgg/5jyRYq2DVH6FjA0gvNP1pZbHrrP2k/qgEgYByqoKdSmB0AqVeEPykQ7cECBTBlfxDp+oq42UxcOgUgQEYzD9fOrpAunFAckGYSy+ye0lBMXaHlMBtusN8p1pgzSC9TqDC9Dfzr9cKwayD8ql7B8deF5qXL/tdgcyX41AF6tfMftS/gq8A3R2wpk8A3VWtAbx0QKk7F75KdZGmcqU/q146YIEF/dEHXRC+1jVAMfPR/J2IkLoGUCfYGzuqCIkGYdgSIEtT0fXORvUFnMCb9tMLIwrJAb33pXYkhY2/nBUikHW348BcBo0KNn9W3iCPOTK+ljHgCgBeWNqray+FA5SLoak9ybMWYLy6HCECAS4bP7cGQgFAXwywDH2FgUjYqa+H9u50GBWofaJAC9XB9qra+2F9gBGA0gEMPjkCgAsHwJTnCDB0rgRJfQY/AzDisEpgoMAgYjtgc+qh8ABY+SscUNSC3N5L7gTbMgnpB+gStBcp7R/AmweuKZAUBYCuBn2RMOWfMagIYPVtnnaA4JT4/CLCIgDQg/aqOy8cvZMHOALeFogpHeGv5lMV6Fj6YwyQgLA/ALKe9gVMZyygTISE9Nv8pDBDp0rQmQYfuv6LggV8zvcFtyvWAbC+mh/8BLPggGJXV3ivIEZ4CNA9+VoGgIbdaZgwTXnzwwyDYAgcuJECRW8qb8PZAdgSUHeCEvhpd4m6k/G9BmxB74Z9TncgI4KfIQD4pv6kQmfz11H/0QWwVGcC4l6/qDlAnVQ2H1owltqaXPCMgGl6T7+bX2VprA51BGC4YRKiRoViCMbQHKCJgGj5qhJICkEIANX9BNyIKaFrX3afRTDqr+iD4QDVUP6ABIfcTf+xTF6IgB0OUfSC4NykccXDAQsDH7uf6jkYrhIIunMxZPBTZ9MeNO5AAleBCXxWgw0BcPhTYwnM4N3y6AcYQyAWRQDZtbfkrzqwllocunggzA2r1pMH1OC7C6YVgAZ3AKhdqi/i8CTAxULoAJUNLwx4+aDWflneQwERWHXASZgxkFUEnQz0xDD+pGH1BZ+1AomK6INABpOSXBB84MT06AgIAOruPsgkDHL06Oo0JBeMHoBaN+iCALe/BcKoQN3Fip4k7UPerSY4zAL49IDHwaErlcJAwhgvGir4qwcwusGiVx0hr/VJ7aS71wLQ3sFKUPsJATbVnYpVC4gMK4pOAtBgrYGrT0Soil70A9IWIU6B7hYHIyZp77DVcu9O0Ky8InBVVh/0XxV+esKqgaIHEPSq+6peAXYRKP0gsEmE0NEB6AEPA1Z/BI2647Qr7mVQdKo+9ccYAPhBiIGHaTlsK8gqARKAnSDcGnSwbnyr4kgDhIOI8H7B+s0SNHogUrA0RyckGiY9Yylb39sAqATbCOQ+oasPhQ5oYOgzXm53zD4WwkhASUdfc0v9BXH6AmmYUbA5hm9dgbEfoCDAt/pBeaBE4P2KBvaD1QK6pEmlhCzc9Blos7+lf8275kBDdgHHQG03iG5qQCqHwn3BASvQQLXBMy8RXvCCco0Q5cSXJMwiZ8BnIUxLDLq49oLbAbYkbAyFPUFU4ckLgtTYEiDDIrDzQvhMrgQdSVD3BsI0BwAVEbqDF1mtfx0Bbvsl1AD2QtA7k0G6Ry/UcQiqEwluaw8B661eQjtYfuU+BKEiIGdf0ju2TPmSRSJDdO8EXHMNP5FANHgIFNqD7IFIyhFga24GY/aj8UP/IBCQKElOkFAMYwtQkwAwukRCZiFUrUGLyuj6QAyUvbEjALLuACsqsDLEy1g3Y92pX9QDaARBd8WaQB6IxHEMCg8YAZfbg1z6dgRsIpD0z6WwhF4SQWXQCQFaSuBCHkgEnJe7RHdzT4et9kGqBE/B74joEj1Q//B38/H89yc7UfIVEuoaUFl/F4Q9FWlp2+l6pXn978IJ8oyAVhKg114InaIX4GfYdWR7Odf59wC2hINB3gfQSwKsAKbWf9M0Vq3Ciy1CBP8sCG2jfSS01WRI7gcU4HVbBxot1wC9lW7Q2PLLFrxcgvYOPflgS4lt45QUaElA0R0mT0TzF4Rsm0W97BhtoEsJOlSIHVXrOEigYe+A8tBI0S1qRf+AIeMeInZDK1zQqHvOUHZe8CrQsu6LOMj/XBZoIAKy+o01t8xrRcVm0yjWCdoGlJ0HGlWRBFxFW4/5z0S0cDy8lR2hjfot6M57CIpN4bxXgPcLPnEBbiVUts4uqNuNhj0/9sI8HTBuDV4eGIu7QmE/IGwpwlYf0MDuQNBKtcACIKA9zOkT6FwtFKdFdepuha95M6gXzaBmJwQXpL2CUu0cQxLaCx0k2y/lQZDsg8aKm+mLaTEfGAmtigDvCK2mows0+QFj4SRAGCgYRXuwDUJb1ZyIKGgQmiYSmsIOCr3sB2ixb6AVLmgBuhIJLdpfCHY5dsWxCDYkQnRLQ0OwToJ1fZsBb/JCV7giwluFcJSoIKEE/tImsx2Y20EWBl+RgHFYqbc/Cil7oSPUJECmo8RwkDxCJ+BwtHi72dS4L4j9AyuULaR9S4KCzkaLV4K26wnWZwPgmA+V+77jSMKip223FnY7UZprLlwBgAbJDnASwthNvyoBnR8A5wZvzhPgUyboiLHR4RpbYWxUDZIHnsSh2d4jpTCwBxIJE+oaNz8czidGlFuDV2eK+HlhIjz2E6aYknkiNZwdcLH1CLpL6AdQeWwLrCTwBpb1b6HwNaoCJQHcJ2Q3NLb7UhyWIuiovlwTQRtZmlyAsL0UGnjwAVCQoVMo4uXzm9Pl6tPmhOfoxDk+mc73LrQnO9PagijRBYEMcEACj6CBEOEQZAIq4M/OHRQ4aRbPIEJvJCJe2beYzj8MHhB0QgCPoFF9Gm4JePGkyQtXYFWgJZEuu8z2YkhnpXrxa552KcGb5ZtvF1Vs1wTEi6R3kAuQQfnrnavfsqO9pIXqwyUR83NPCQgbxU+Ax0vpWWGpY/ASBdELtRNGJNwHdgWc9f8ibG8vEgHpKoGwHVBfQI3aX8zD333mjHhmEl2tEIGvy7FFiQ43fwkbd3NUEbBbZ8UzxYrrx1l7paYQSx+ovz3gQqdn0fHqplq5YQFnF1iPL07B/hx9VgT5YqndBTS+rKAgxoBpeE4InKlIngAfICVMhtg1bGIXg87NlDDFBPANNMI9BIiSeB8BrAsIt6Jhdzg2bIyli3XYF3zdkgEHkkD/WQdaPuhd9AO4B8CXzteACwp2NCQq6sY3nLQRr1LyizbzBZu8xLVutEe/7QkAs4e6QNeS1pfUBgqS6rEWpBNz9xdrVhdrS75e1W4O0dz8KrjHThvM1bfR4Zsp8OXU+TLKDDiovafjlUMyIrtr1KW+Yt3ehQtkrT/QJJwCc03Ai6QUNKz3n12RFM9Gur5OvXDJ/gJ+ifPxmJ8RUMKo559dan/x3qv3JLi8X0G+dDvAFwdq2mMA0qEvuKfoEx+8RsNe31wwX7lRwwYuKw6I4zuxPhEZTwigVl4ltwzZIVJ6ogY5vtJG5+LC/f3tPOSaGPDDqAIvOADuJBO/VGwSqfSl9HNDeKV43hYpr1rPrpCSEPADQl5LSwJiz49ghpsq0M20/J6DRXMIEJmW+r412x4Ir5nvZHThh4V5SeAraBUBGXykgZ2A2WfDZ1cUxr9saZjyOFd1wWNvdNm+gO2rSg7IN9WyKEQKpMi+xC9GRNhUooN6GOUUA6ctkxr+AEu7bBVzYPcQ2dxGk2+mh7fW9LIYTJmIIDfo9okwm75ovJFjPSUhdqZ8gN6SC4IDqOiFmyqmG2pahxKBZ/ie+kjKxvpUeCXcx1Yy2bCRLsl37s0lfMsrjw7gm6jCHeZLCmyl5AgphlH9DRXFrVt1uzQDT/AFvoNAT+iyBpQeaHakFYYhFEBHScIVIdfD4pvwjT7DTT/ZgUxCGIa7y1dOuKCArR1IMCq2FKtc3sZ3+x1UMsxiCHnC/0IuyATQI1WqW+0u8EzIOCJQUPEqJTF2OzqkiOMOPimvAXomAB6jEzwQKWDwvmKas1XiXOglcOnjwpfmIngDh3MWsTgnZv0tAfGhGjUFUlKxvox/qbmqORbwwvX97LdyUDmW0o0EH/wW9W9bAvJX2t57nld7RYaNnwD3xzfgmMHiDf7LtZtABfwFHB+fMwiwVfpK6CEbPhbJq+GvYSva0sCuuBhvqchjghths/t4NcWDljYUSL2ESHiBDlh/XrIe9YLPstHwTpagXpJg27jhgkgAPiBtuWEHnUkIq/fUB3IXIRcPUKSn3lyvdfM9VgUC+K1eXfmorYqMSYGUX2dHg1wQURNQP+NGC1ou1mlWL+ADEa0mAJ8ph08ZkpKEHQ3sgi0RGLi0HClI69ksBZ33oBHwIoAel1dSEElI07vVA+QE/wkZvkaEm6FfgIdpoccFBgLigxWRAilJqGgovpZ3eQL8PRnsh4KQRPz2uygpTlS0KwJCh7ggIdIQVx5XSL2/mvJvWh8Df2HtNIer+ruWBtkukeJRpL9tiRTPd3y+5PdZO+T9b3oJuPr1b/xksVTLZ9d+95peXEYL21/1+S9sV/nknR/7t7YPB+as/0Vf/cU/xPv65LnX3/zX25/1N/2h//MnX36893evvX3S320Vf8Tff/rb7fjO7/fdAH/w2pv80O//4//9D6WdThQ7GUcdAAAAAElFTkSuQmCC",
    hue = "iVBORw0KGgoAAAANSUhEUgAAABAAAAEACAIAAAA1MGEZAAAAeklEQVR42u3bMQpEIRBEwR6Qvf95P4J7hs5EyrzyRw/OSfdWfgAAAAAAvALm7BLssh3WFwAAAAAAXgGTtgRS1gkAAAAAAPeCSbkiTMoVYaWsEwAAAAAA7gWTckVY5YEDAAAAAICLweyyBOZkt7vGBwAAAADAI2Da7wx/ZKWOwUK2waEAAAAASUVORK5CYII=",
    alpha = "iVBORw0KGgoAAAANSUhEUgAAACAAAAEACAQAAAB4qLz9AAAAVklEQVR42u3MMQ0AAAgDsC1BEP7VIYK3FdBufiYVCAQCgUAgEAgEAoFAIBAIBAKBQCAQCAQCgUAgEAgEAoFAIBAIBAKBQCAQCAQCgUAgEAgEAoFAIPg4l4QFLU3fMaAAAAAASUVORK5CYII=",
}
local function preloadMaps()
    for k, v in pairs(BuiltinMaps) do
        if not MapCache[k] then
            local ok, d = pcall(base64decode, v)
            if ok and type(d) == "string" and #d > 32 then MapCache[k] = d end
        end
    end
end

local function paragraphLines(content)
    local lines = {}
    for ln in (tostring(content or "") .. "\n"):gmatch("(.-)\n") do table.insert(lines, ln) end
    if #lines > 0 and lines[#lines] == "" then table.remove(lines) end
    return lines
end
local function alignOf(a)
    a = tostring(a or ""):lower()
    if a:find("center") or a:find("middle") then return "center" end
    if a:find("right") then return "right" end
    return "left"
end
local LastErr = {}
local function safe(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, ...)
    if not ok then
        local msg = tostring(err)
        local now = tick()
        if LastErr[msg] and now - LastErr[msg] < 5 then return end
        LastErr[msg] = now
        warn("[Fluent] callback error: " .. msg)
        if UI._errorHandler then pcall(UI._errorHandler, (msg:gsub("^.-:%d+: ", "")), msg); return end
        pcall(function() UI:Notify({ Title = "Callback error", Content = tostring(err):gsub("^.-:%d+: ", ""):sub(1, 140), Duration = 6 }) end)
    end
end

local function exposeValue(el, getter, setter)
    function el:Get() return getter(el) end
    function el:SetTitle(t) el.title = tostring(t); State.Dirty = true; return el end
    function el:SetDescription(d) el.desc = (d ~= nil and d ~= "") and tostring(d) or nil; State.Dirty = true; return el end
    function el:Destroy()
        if el._group then
            for i, e in ipairs(el._group.elements) do if e == el then table.remove(el._group.elements, i); break end end
        end
        if el.id then Options[el.id] = nil end
        local function unbind(k) for i, b in ipairs(AllKeybinds) do if b == k then table.remove(AllKeybinds, i); break end end end
        if el.kind == "keybind" then unbind(el) end
        if el.keybind then unbind(el.keybind) end
        el._destroyed = true
    end
    return setmetatable(el, {
        __index = function(_, k) if k == "Value" then return getter(el) end end,
        __newindex = function(t, k, v)
            if k == "Value" then if setter then setter(el, v) end
            elseif k == "Title" then el:SetTitle(v)
            elseif k == "Description" then el:SetDescription(v)
            else rawset(t, k, v) end
        end,
    })
end

local function mkDivider(c)
    return exposeValue({ kind = "divider", hover = newSpring(0, 14) }, function() return nil end)
end
local function mkSpace(c)
    return exposeValue({ kind = "space", height = (c and c.Height) or 10, hover = newSpring(0, 14) }, function() return nil end)
end
local function mkCode(c)
    local el = { kind = "code", title = c.Title or "Code", code = tostring(c.Code or ""), onCopy = c.OnCopy, hover = newSpring(0, 14) }
    el.lines = paragraphLines(el.code)
    function el:SetCode(s) el.code = tostring(s or ""); el.lines = paragraphLines(el.code); return el end
    return exposeValue(el, function() return el.code end, function(_, v) el:SetCode(v) end)
end
local function parseRatio(r)
    if type(r) == "number" and r > 0 then return 1 / r end
    local a, b = tostring(r or "16:9"):match("(%d+%.?%d*)%s*[:/x]%s*(%d+%.?%d*)")
    if a and b and tonumber(a) > 0 then return tonumber(b) / tonumber(a) end
    return 9 / 16
end
local function mkImage(c)
    local el = { kind = "image", ratio = parseRatio(c.AspectRatio), radius = c.Radius or 6, hover = newSpring(0, 14) }
    local function isPng(d) return type(d) == "string" and #d > 32 and d:sub(1, 4) == string.char(137, 80, 78, 71) end
    local function setImage(src)
        el.data = nil
        if type(src) ~= "string" or src == "" then return end
        if src:sub(1, 4) == "http" then
            local url = src
            if not src:lower():match("%.png$") and not src:find("images.weserv.nl", 1, true) then
                url = "https://images.weserv.nl/?url=" .. src:gsub("^https?://", "") .. "&w=800&output=png"
            end
            loadIcon(url, function(d) if isPng(d) then el.data = d end end)
        elseif isPng(src) then
            el.data = src
        end
    end
    setImage(c.Image)
    function el:SetImage(src) setImage(src); return el end
    function el:SetAspectRatio(r) el.ratio = parseRatio(r); return el end
    return exposeValue(el, function() return el.data end, function(_, v) setImage(v) end)
end

local function mkButtonRow(c)
    return exposeValue({ kind = "buttonrow", buttons = c.Buttons or {}, hover = newSpring(0, 14) }, function() return nil end)
end

local function mkParagraph(c)
    local el = { kind = "paragraph", title = c.Title or "Paragraph", hover = newSpring(0, 14),
        titleAlign = alignOf(c.TitleAlignment), contentAlign = alignOf(c.ContentAlignment), callback = c.Callback }
    el.value = tostring(c.Content or "")
    el.lines = paragraphLines(el.value)
    function el:SetContent(content)
        State.Dirty = true
        el.value = tostring(content or "")
        el.lines = paragraphLines(el.value)
        safe(el.callback, el.value)
        safe(el.changed, el.value)
        return el
    end
    el.SetValue = el.SetContent
    function el:OnChanged(fn) el.changed = fn; safe(fn, el.value, el.value); return el end
    return exposeValue(el, function() return el.value end, function(_, v) el:SetContent(v) end)
end

local function mkButton(c)
    local el = { kind = "button", title = c.Title or c.Text or "Button", desc = c.Description,
        callback = c.Callback, value = c.Value, hover = newSpring(0, 14), rightIcon = "chevron-right" }
    loadIcon("chevron-right", function(data) el.rightIconData = data end)
    return exposeValue(el, function() return el.value end, function() end)
end

local function mkToggle(c)
    local el = { kind = "toggle", title = c.Title or c.Text or "Toggle", desc = c.Description,
        value = c.Default and true or false, callback = c.Callback,
        hover = newSpring(0, 14), anim = newSpring(c.Default and 1 or 0, 18) }
    function el:OnChanged(fn) el.changed = fn; safe(fn, el.value, el.value); return el end
    function el:SetValue(v)
        State.Dirty = true
        el.value = not not v
        el.anim.goal = el.value and 1 or 0
        safe(el.callback, el.value)
        safe(el.changed, el.value)
    end
    return exposeValue(el, function() return el.value end, function(_, v) el:SetValue(v) end)
end

local function mkSlider(c)
    local el = { kind = "slider", title = c.Title or "Slider", desc = c.Description,
        min = c.Min or 0, max = c.Max or 100, value = c.Default or c.Min or 0,
        rounding = c.Rounding or 0, callback = c.Callback, hover = newSpring(0, 14) }
    local span = math.max(1e-6, el.max - el.min)
    local function roundv(v)
        v = clamp(v, el.min, el.max)
        if el.rounding > 0 then local m = 10 ^ el.rounding; return math.floor(v * m + 0.5) / m end
        return math.floor(v + 0.5)
    end
    el.value = roundv(el.value)
    el.frac = newSpring((el.value - el.min) / span, 20)
    function el:OnChanged(fn) el.changed = fn; safe(fn, el.value, el.value); return el end
    function el:SetValue(v)
        State.Dirty = true
        local old = el.value
        el.value = roundv(v)
        el.frac.goal = (el.value - el.min) / span
        safe(el.callback, el.value, old)
        safe(el.changed, el.value, old)
    end
    return exposeValue(el, function() return el.value end, function(_, v) el:SetValue(v) end)
end

local function mkDropdown(c)
    local el = { kind = "dropdown", title = c.Title or "Dropdown", desc = c.Description,
        options = c.Options or c.Values or { "None" }, multi = c.Multi or false, callback = c.Callback,
        hover = newSpring(0, 14), maxItems = c.MaxItems or 6, scroll = 0,
        displayer = c.Displayer, allowNull = c.AllowNull or false,
        searchable = c.Searchable or false, searchText = "", searchPlaceholder = c.SearchPlaceholder or "Search..." }
    if el.multi then
        el.value = {}
        if type(c.Default) == "table" then for _, v in ipairs(c.Default) do el.value[v] = true end end
    else
        local d = c.Default
        if type(d) == "number" and el.options[d] ~= nil then el.value = el.options[d]
        elseif d ~= nil then el.value = d
        else el.value = el.options[1] end
    end
    function el:OnChanged(fn) el.changed = fn; safe(fn, el.value, el.value); return el end
    function el:SetValue(v)
        State.Dirty = true
        if el.multi then
            local want = {}
            if type(v) == "table" then
                for k, on in pairs(v) do
                    if type(k) == "number" then want[on] = true elseif on then want[k] = true end
                end
            end
            local nv = {}
            for _, o in ipairs(el.options) do if want[o] then nv[o] = true end end
            el.value = nv
        else
            el.value = v
        end
        safe(el.callback, el.value)
        safe(el.changed, el.value)
    end
    function el:SetValues(list)
        State.Dirty = true
        el.options = list or el.options
        el.scroll = 0
        if not el.multi then
            local ok = false
            for _, o in ipairs(el.options) do if o == el.value then ok = true; break end end
            if not ok and not el.allowNull then el.value = el.options[1] end
        end
        return el
    end
    return exposeValue(el, function() return el.value end, function(_, v) el:SetValue(v) end)
end

local function normMode(m)
    m = tostring(m or "Toggle"):lower()
    if m == "always" then return "Always" end
    if m == "hold" then return "Hold" end
    return "Toggle"
end
local function keyHeld(vk)
    if not vk then return false end
    if vk == 0x01 then return ismouse1pressed() end
    local k = Input.keys[vk]
    return (k and k.held) or false
end
local function mkKeybind(c)
    local el = { kind = "keybind", title = c.Title or "Keybind", desc = c.Description,
        key = nil, keyName = "None", mode = normMode(c.Mode), toggled = false,
        callback = c.Callback, changedCallback = c.ChangedCallback, hover = newSpring(0, 14) }
    el.key, el.keyName = resolveKey(c.Default or c.Value)
    function el:OnChanged(fn) el.changed = fn; safe(fn, el.keyName, el.keyName); return el end
    function el:OnClick(fn) el.clicked = fn; return el end
    function el:GetState()
        if State.Focused and el.mode ~= "Always" then return false end
        if el.mode == "Always" then return true end
        if el.mode == "Toggle" then return el.toggled end
        return keyHeld(el.key)
    end
    function el:DoClick()
        if el.mode == "Toggle" then el.toggled = not el.toggled end
        safe(el.callback, el.toggled)
        safe(el.clicked, el.toggled)
    end
    function el:SetValue(key, mode)
        State.Dirty = true
        el.key, el.keyName = resolveKey(key)
        if mode then el.mode = normMode(mode) end
        safe(el.changedCallback, el.keyName)
        safe(el.changed, el.keyName)
    end
    table.insert(AllKeybinds, el)
    return exposeValue(el, function() return el.keyName end, function(_, v) el:SetValue(v) end)
end

local function mkColorpicker(c)
    local el = { kind = "colorpicker", title = c.Title or "Color", desc = c.Description,
        value = c.Default or Color3.fromRGB(255, 255, 255), callback = c.Callback, hover = newSpring(0, 14) }
    el.h, el.s, el.v = rgbToHsv(el.value)
    el.hasAlpha = c.Transparency ~= nil or c.Alpha ~= nil
    el.alpha = c.Alpha or (c.Transparency ~= nil and (1 - c.Transparency)) or 1
    el.updateOnChange = c.UpdateOnChange or c.UpdateWhileSliding or false
    function el:OnChanged(fn) el.changed = fn; safe(fn, el.value, el.value); return el end
    function el:SetValue(col)
        State.Dirty = true
        el.value = col; el.h, el.s, el.v = rgbToHsv(col)
        safe(el.callback, col)
        safe(el.changed, col)
    end
    function el:SetValueRGB(col, transparency)
        if transparency ~= nil then el.alpha = clamp(1 - transparency, 0, 1) end
        el:SetValue(col)
    end
    return exposeValue(el, function() return el.value end, function(_, v) el:SetValue(v) end)
end

local function mkInput(c)
    local el = { kind = "input", title = c.Title or "Input", desc = c.Description,
        text = c.Default or "", placeholder = c.Placeholder or "", numeric = c.Numeric or false,
        finished = c.Finished or false, callback = c.Callback, hover = newSpring(0, 14), ul = newSpring(0, 20),
        maxLength = c.MaxLength, clearOnFocusLost = c.ClearOnFocusLost or false }
    if el.maxLength and #el.text > el.maxLength then el.text = el.text:sub(1, el.maxLength) end
    function el:OnChanged(fn) el.changed = fn; safe(fn, el.text, el.text); return el end
    function el:SetValue(v)
        State.Dirty = true
        v = tostring(v)
        if el.numeric and tonumber(v) == nil and #v > 0 then return end
        if el.maxLength and #v > el.maxLength then v = v:sub(1, el.maxLength) end
        el.text = v
        safe(el.callback, el.text)
        safe(el.changed, el.text)
    end
    return exposeValue(el, function() return el.text end, function(_, v) el:SetValue(v) end)
end

local function ddDisplay(el)
    local function disp(v) if el.displayer then return tostring(el.displayer(v)) end return tostring(v) end
    if el.multi then
        local parts = {}
        for _, opt in ipairs(el.options) do if el.value[opt] then parts[#parts + 1] = disp(opt) end end
        if #parts == 0 then return "None" end
        if #parts <= 2 then return table.concat(parts, ", ") end
        return #parts .. " selected"
    end
    if el.value == nil then return "None" end
    return disp(el.value)
end

local function blurField()
    local f = State.Focused
    if f and f.onCommit then f.onCommit(f.buf) end
    State.Focused = nil
end

local cardHeight
local function contentW() return State.Win.w - RAIL_W - 28 end

local function sliderValueText(el)
    return (el.rounding and el.rounding > 0) and string.format("%." .. el.rounding .. "f", el.value) or tostring(math.floor((el.value or 0) + 0.5))
end
local function rightReserve(el, w)
    local k = el.kind
    if k == "toggle" then return D(36, 32) + 22 + (el.keybind and (D(48, 44) + 10) or 0) end
    if k == "dropdown" then return math.min(160, math.floor(w * 0.46)) + 22 end
    if k == "keybind" then return 84 + 22 end
    if k == "colorpicker" then return D(32, 28) + 22 end
    if k == "input" then return el.fullWidth and 10 or (math.min(170, math.floor(w * 0.5)) + 22) end
    if k == "slider" then return textW(sliderValueText(el), 12) + 14 + 12 end
    if k == "button" then return el.rightIconData and 36 or 12 end
    return 12
end
local function labelLines(el, w)
    local tx = el.icon and 38 or 14
    local avail = math.max(40, math.floor(w - tx - rightReserve(el, w)))
    local dAvail = el.kind == "slider" and math.max(40, math.floor(w - tx - 14)) or avail
    local key = avail .. ":" .. dAvail .. ":" .. tostring(el.title) .. ":" .. tostring(el.desc)
    if el._lblKey ~= key then
        el._tl = wrapText(el.title or "", 13, avail)
        el._dl = el.desc and wrapText(el.desc, 12, dAvail) or nil
        el._lblKey = key
    end
    return el._tl, el._dl
end
local function labelExtra(el, w)
    local tl, dl = labelLines(el, w)
    return ((#tl - 1) + (dl and (#dl - 1) or 0)) * D(15, 14)
end
cardHeight = function(el, w)
    w = w or contentW()
    local k = el.kind
    if k == "divider" then return 9 end
    if k == "buttonrow" then return D(38, 30) end
    if k == "space" then return el.height end
    if k == "code" then return 54 + #el.lines * 14 end
    if k == "image" then return math.max(20, math.floor(w * el.ratio + 0.5)) end
    if k == "columns" then
        local n = #el.cols
        if n == 0 then return 1 end
        local colW = (w - el.gap * (n - 1)) / n
        local best = 0
        for _, col in ipairs(el.cols) do
            local h = 0
            for i, c in ipairs(col.elements) do h = h + cardHeight(c, colW) + (i > 1 and el.gap or 0) end
            if h > best then best = h end
        end
        return math.max(best, 1)
    end
    if el.kind == "paragraph" then return D(42, 34) + #el.lines * D(15, 14) end
    local extra = labelExtra(el, w)
    if el.kind == "slider" then return (el.desc and D(66, 54) or D(50, 40)) + extra end
    if el.kind == "dropdown" then return (el.desc and D(60, 48) or D(44, 34)) + extra end
    return (el.desc and D(54, 44) or D(38, 30)) + extra
end

local function processEl(el, idp, x, y, w, h, dt, z, block)
    local hovered = inBounds(x, y, w, h) and not State.Drag and not block
    local interactive = el.kind ~= "paragraph"

    if el.kind == "space" then return end
    if el.kind == "divider" then
        line(idp .. ".ln", x + 4, y + 4, x + w - 4, y + 4, Theme.TitleBarLine, 0.8, z)
        return
    end
    if el.kind == "image" then
        if el.data then
            image(idp .. ".im", el.data, x, y, w, h, 1, z, UI.ImageRounding and el.radius or 0)
        else
            rect(idp .. ".ph", x, y, w, h, Theme.Element, OP.Element, z, el.radius)
            text(idp .. ".pt", "loading image...", x + w / 2, y + h / 2, 12, Theme.SubText, z + 1, true)
        end
        return
    end
    if el.kind == "columns" then
        local n = #el.cols
        if n == 0 then return end
        local colW = (w - el.gap * (n - 1)) / n
        for ci, col in ipairs(el.cols) do
            local cx = math.floor(x + (ci - 1) * (colW + el.gap))
            local cy = y
            for ei, c in ipairs(col.elements) do
                local pw = math.max(40, math.floor(colW) - 28)
                if c.kind == "paragraph" and (c._wrapW ~= pw or c._wrapSrc ~= c.value) then
                    c.lines = wrapText(c.value, 12, pw); c._wrapW = pw; c._wrapSrc = c.value
                end
                local ch = cardHeight(c, colW)
                processEl(c, idp .. "c" .. ci .. "_" .. ei, cx, cy, math.floor(colW), ch, dt, z, block)
                cy = cy + ch + el.gap
            end
        end
        return
    end

    if interactive then el.hover.goal = hovered and 1 or 0 end
    springStep(el.hover, dt)
    if not el.bare then
        rect(idp .. ".bg", x, y, w, h, Theme.Element, lerp(OP.Element, OP.ElementHover, el.hover.v), z, 5)
        outline(idp .. ".bd", x, y, w, h, Theme.ElementBorder, OP.Border, z + 1, 5)
    end

    if el.kind == "buttonrow" then
        local n = #el.buttons
        if n == 0 then return end
        local pad, gap = 6, 6
        local bw = (w - pad * 2 - gap * (n - 1)) / n
        local bh = h - pad * 2
        for i, b in ipairs(el.buttons) do
            local bx = math.floor(x + pad + (i - 1) * (bw + gap))
            local by = y + pad
            local bwi = math.floor(bw)
            local hov = not block and inBounds(bx, by, bwi, bh)
            local acc = b.Accent
            local op = acc and (hov and 1 or 0.85) or (hov and (Input.down and 1 or 0.95) or OP.Control)
            rect(idp .. ".b" .. i, bx, by, bwi, bh, acc and Theme.Accent or Theme.Control, op, z + 2, 5)
            outline(idp .. ".bo" .. i, bx, by, bwi, bh, acc and Theme.Accent or Theme.ElementBorder, 0.6, z + 3, 5)
            text(idp .. ".bt" .. i, tostring(b.Title or "Button"), bx + bwi / 2, by + bh / 2, 12,
                acc and Color3.fromRGB(15, 15, 15) or Theme.Text, z + 4, true)
            if hov and Input.clicked then safe(b.Callback) end
        end
        return
    end

    if el.kind == "code" then
        text(idp .. ".t", el.title, x + 14, y + 11, 13, Theme.Text, z + 2)
        local bw, bh = 56, 20
        local bx, by = x + w - 12 - bw, y + 8
        local bHover = not block and inBounds(bx, by, bw, bh)
        rect(idp .. ".cb", bx, by, bw, bh, Theme.Control, bHover and 0.95 or OP.Control, z + 2, 5)
        outline(idp .. ".cbd", bx, by, bw, bh, Theme.ElementBorder, 0.6, z + 3, 5)
        local copied = el.copiedT and tick() - el.copiedT < 1.5
        text(idp .. ".cbt", copied and "Copied" or "Copy", bx + bw / 2, by + bh / 2, 11, copied and Theme.Accent or Theme.Text, z + 3, true)
        if bHover and Input.clicked then
            pcall(setclipboard, el.code)
            el.copiedT = tick()
            safe(el.onCopy, el.code)
        end
        local px, py = x + 10, y + 36
        rect(idp .. ".bx", px, py, w - 20, #el.lines * 14 + 8, Color3.new(0, 0, 0), 0.25, z + 1, 4)
        for i, ln in ipairs(el.lines) do
            text(idp .. ".l" .. i, ln, px + 8, py + 4 + (i - 1) * 14, 12, Theme.SubText, z + 2, false, nil, 5)
        end
        return
    end

    if el.kind == "paragraph" then
        local function alignedX(align, s, size)
            if align == "center" then return x + math.floor(w / 2), true end
            if align == "right" then return x + w - 14 - textW(s, size), false end
            return x + 14, false
        end
        local tx, tc = alignedX(el.titleAlign, el.title, 13)
        text(idp .. ".t", el.title, tx, y + D(12, 8), 13, Theme.Text, z + 2, tc)
        local ly = y + D(32, 26)
        for i, ln in ipairs(el.lines) do
            local lx, lc = alignedX(el.contentAlign, ln, 12)
            text(idp .. ".l" .. i, ln, lx, ly, 12, Theme.SubText, z + 2, lc)
            ly = ly + D(15, 14)
        end
        return
    end

    local tLines, dLines = labelLines(el, w)
    local LH = D(15, 14)
    local extraH = ((#tLines - 1) + (dLines and (#dLines - 1) or 0)) * LH
    local titleY = (el.desc or el.kind == "slider") and (y + D(11, 7)) or (y + math.floor((h - 14 - (#tLines - 1) * LH) / 2))
    local titleX = x + 14
    if el.icon then
        if el.iconData then image(idp .. ".ic", el.iconData, x + 14, y + math.floor((h - 16) / 2), 16, 16, 0.85, z + 2) end
        titleX = x + 38
    end
    for i, ln in ipairs(tLines) do
        text(idp .. ".t" .. (i > 1 and i or ""), ln, titleX, titleY + (i - 1) * LH, 13, Theme.Text, z + 2)
    end
    if dLines then
        local dy = titleY + D(16, 15) + (#tLines - 1) * LH
        for i, ln in ipairs(dLines) do
            text(idp .. ".d" .. (i > 1 and i or ""), ln, titleX, dy + (i - 1) * LH, 12, Theme.SubText, z + 2)
        end
    end

    if el.kind == "button" then
        if hovered and Input.down then rect(idp .. ".bg", x, y, w, h, Theme.Element, OP.ElementHover + 0.08, z, 5) end
        if el.rightIconData then image(idp .. ".rc", el.rightIconData, x + w - 26, y + math.floor((h - 16) / 2), 16, 16, 0.7, z + 2) end
        if hovered and Input.clicked then safe(el.callback, el.value) end

    elseif el.kind == "toggle" then
        local pillW, pillH = D(36, 32), D(18, 16)
        local px = x + w - 12 - pillW
        local py = y + math.floor((h - pillH) / 2)
        local chipHit = false
        if el.keybind then
            local kb = el.keybind
            local listening = (State.KBListening == kb)
            local chW, chH = D(48, 44), D(20, 18)
            local chX = px - 10 - chW
            local chY = y + math.floor((h - chH) / 2)
            chipHit = not block and inBounds(chX, chY, chW, chH)
            rect(idp .. ".tkb", chX, chY, chW, chH, Theme.Control, chipHit and 0.95 or OP.Control, z + 2, 5)
            outline(idp .. ".tkbd", chX, chY, chW, chH, listening and Theme.Accent or Theme.ElementBorder, 0.6, z + 3, 5)
            local kt = listening and "..." or ("[" .. (kb.keyName or "None") .. "]")
            text(idp .. ".tkt", kt, chX + chW / 2, chY + chH / 2, 11, listening and Theme.Accent or Theme.Text, z + 3, true)
            if chipHit and Input.clicked then State.KBListening = kb end
        end
        if hovered and Input.clicked and not chipHit then
            el.value = not el.value
            el.anim.goal = el.value and 1 or 0
            safe(el.callback, el.value)
            safe(el.changed, el.value)
        end
        el.anim.v=el.anim.goal
        local t = el.anim.v
        rect(idp .. ".pill", px, py, pillW, pillH, Theme.Accent, t, z + 2, 9)
        outline(idp .. ".pilb", px, py, pillW, pillH, lerpColor(Theme.ToggleSlider, Theme.Accent, t), 0.55, z + 3, 9)
        circle(idp .. ".knob", px + lerp(pillH / 2, pillW - pillH / 2, t), py + pillH / 2, pillH / 2 - 3, Color3.new(1, 1, 1), lerp(0.85, 1, t), z + 4)

    elseif el.kind == "slider" then
        local tx, tw = x + 14, w - 28
        local ty = y + (el.desc and D(50, 42) or D(34, 27)) + extraH
        local editing = State.Focused and State.Focused.owner == el
        local vs = (el.rounding and el.rounding > 0) and string.format("%." .. el.rounding .. "f", el.value) or tostring(math.floor(el.value + 0.5))
        local shownV, vselX, vselW = vs, 0, 0
        if editing then
            local blink = math.floor(tick() * 2) % 2 == 0
            shownV, vselX, vselW = fieldLayout(State.Focused.buf, State.Focused.caret, State.Focused.sel, 12, 120, blink)
        end
        local vwid = textW(shownV, 12)
        local vx = x + w - 14 - vwid
        local vHover = not block and inBounds(vx - 6, y + D(8, 4), vwid + 12, 18)
        if editing and vselW > 0 then rect(idp .. ".vsel", vx + vselX, y + D(9, 5), vselW, 15, Theme.Accent, 0.30, z + 1, 1) end
        text(idp .. ".v", shownV, vx, y + D(11, 7), 12, editing and Theme.Accent or Theme.SubText, z + 2)
        if not editing and Input.down and not block and (el.dragging or (Input.clicked and not vHover and inBounds(tx - 6, ty - 8, tw + 12, 18))) then
            el.dragging = true
            local f = clamp((Input.mx - tx) / tw, 0, 1)
            local raw = el.min + f * (el.max - el.min)
            local v = (el.rounding and el.rounding > 0) and tonumber(string.format("%." .. el.rounding .. "f", raw)) or math.floor(raw + 0.5)
            if v ~= el.value then
                local old = el.value
                el.value = v
                el.frac.goal = (el.value - el.min) / math.max(1e-6, el.max - el.min)
                safe(el.callback, v, old)
                safe(el.changed, v, old)
            end
        elseif not Input.down then
            el.dragging = false
        end
        if not editing and vHover and Input.clicked then
            State.KBListening = nil; State.Overlay = nil; el.dragging = false
            State.Focused = { owner = el, id = "value", buf = vs, numeric = true, live = false,
                onCommit = function(buf) local n = tonumber(buf); if n then el:SetValue(n) end end }
        elseif editing and Input.clicked and not vHover then
            blurField()
        end
        springStep(el.frac, dt)
        local f = clamp(el.frac.v, 0, 1)
        rect(idp .. ".trk", tx, ty, tw, 4, Theme.ToggleSlider, 0.30, z + 2, 2)
        rect(idp .. ".fil", tx, ty, math.max(0, tw * f), 4, Theme.Accent, 1, z + 3, 2)
        circle(idp .. ".knb", tx + tw * f, ty + 2, 6, Theme.Text, 1, z + 4)

    elseif el.kind == "dropdown" then
        local boxH = D(26, 22)
        local boxW = math.min(160, math.floor(w * 0.46))
        local bx = x + w - 12 - boxW
        local by = (el.desc and extraH == 0) and (y + D(28, 22)) or (y + math.floor((h - boxH) / 2))
        local bHover = not block and inBounds(bx, by, boxW, boxH)
        rect(idp .. ".db", bx, by, boxW, boxH, Theme.Control, bHover and 0.95 or OP.Control, z + 2, 5)
        outline(idp .. ".dbd", bx, by, boxW, boxH, Theme.ElementBorder, 0.5, z + 3, 5)
        text(idp .. ".dt", ddDisplay(el), bx + 8, by + D(6, 4), 12, Theme.Text, z + 3)
        local chx, chy = bx + boxW - 17, by + math.floor(boxH / 2) - 2
        for k = 0, 1 do
            line(idp .. ".dc1" .. k, chx, chy + k, chx + 4, chy + 4 + k, Theme.SubText, 1, z + 3)
            line(idp .. ".dc2" .. k, chx + 4, chy + 4 + k, chx + 8, chy + k, Theme.SubText, 1, z + 3)
        end
        if bHover and Input.clicked then
            el.searchText = ""; el.scroll = 0
            State.Overlay = { kind = "dropdown", el = el, x = bx, y = by + boxH + 4, belowY = by + boxH + 4, boxTop = by, w = boxW, focusSearch = el.searchable }
        end

    elseif el.kind == "keybind" then
        local boxH, boxW = D(26, 22), 84
        local bx = x + w - 12 - boxW
        local by = y + math.floor((h - boxH) / 2)
        local listening = (State.KBListening == el)
        local bHover = not block and inBounds(bx, by, boxW, boxH)
        rect(idp .. ".kb", bx, by, boxW, boxH, Theme.Control, bHover and 0.95 or OP.Control, z + 2, 5)
        outline(idp .. ".kbd", bx, by, boxW, boxH, listening and Theme.Accent or Theme.ElementBorder, 0.6, z + 3, 5)
        local txt = listening and "..." or ("[" .. (el.keyName or "None") .. "]")
        text(idp .. ".kt", txt, bx + boxW / 2, by + boxH / 2, 12, listening and Theme.Accent or Theme.Text, z + 3, true)
        if bHover and Input.clicked then State.KBListening = el end
        if bHover and Input.rclicked and not listening then
            State.Overlay = { kind = "kbmode", el = el, x = bx, y = by + boxH + 4, w = boxW }
        end

    elseif el.kind == "colorpicker" then
        local sw, swh = D(32, 28), D(20, 18)
        local bx = x + w - 12 - sw
        local by = y + math.floor((h - swh) / 2)
        local bHover = not block and inBounds(bx, by, sw, swh)
        if el.hasAlpha then rect(idp .. ".cwbk", bx, by, sw, swh, Color3.fromRGB(55, 55, 55), 1, z + 2, 5) end
        rect(idp .. ".cw", bx, by, sw, swh, el.value, el.hasAlpha and el.alpha or 1, z + 3, 5)
        outline(idp .. ".cwd", bx, by, sw, swh, Theme.ElementBorder, 0.6, z + 4, 5)
        if bHover and Input.clicked then
            State.Overlay = { kind = "colorpicker", el = el, ax = bx + sw, ay = by + swh + 4,
                origH = el.h, origS = el.s, origV = el.v, origAlpha = el.alpha }
        end

    elseif el.kind == "input" then
        local boxH = D(26, 22)
        local boxW = math.min(170, math.floor(w * 0.5))
        local bx = x + w - 12 - boxW
        local by = y + math.floor((h - boxH) / 2)
        if el.fullWidth then
            boxW = el.bare and w or (w - 24)
            bx = el.bare and x or (x + 12)
        end
        local focused = State.Focused and State.Focused.owner == el
        local bHover = not block and inBounds(bx, by, boxW, boxH)
        rect(idp .. ".ib", bx, by, boxW, boxH, Theme.Control, focused and 0.95 or OP.Control, z + 2, 5)
        outline(idp .. ".ibd", bx, by, boxW, boxH, focused and Theme.Accent or Theme.ElementBorder, 0.6, z + 3, 5)
        el.ul.goal = focused and 1 or 0
        local ulw = boxW * springStep(el.ul, dt)
        if ulw > 0.5 then rect(idp .. ".ul", bx + (boxW - ulw) / 2, by + boxH - 2, ulw, 2, Theme.Accent, 1, z + 4, 0) end
        local raw = (focused and State.Focused.buf) or el.text or ""
        local inStartI = 1
        if raw == "" and not focused then
            text(idp .. ".it", el.placeholder or "", bx + 8, by + D(6, 4), 12, Theme.SubText, z + 3)
        else
            local cpos = (focused and State.Focused.caret) or 0
            local blink = focused and math.floor(tick() * 2) % 2 == 0
            local vis, selX, selW, si = fieldLayout(raw, cpos, focused and State.Focused.sel, 12, boxW - 16, blink)
            inStartI = si
            if selW > 0 then rect(idp .. ".isel", bx + 8 + selX, by + D(5, 3), selW, 16, Theme.Accent, 0.30, z + 2, 1) end
            text(idp .. ".it", vis, bx + 8, by + D(6, 4), 12, Theme.Text, z + 3)
        end
        local function clickCaret(buf) return math.max(0, math.min((inStartI - 1) + caretFromClick(buf:sub(inStartI), bx + 8, Input.mx, 12), #buf)) end
        if bHover and Input.clicked then
            if not focused then
                State.KBListening = nil; State.Overlay = nil
                State.Focused = { owner = el, id = "text", buf = el.text or "", numeric = el.numeric, maxLength = el.maxLength,
                    caret = #(el.text or ""),
                    live = not el.finished,
                    onType = function(buf) el.text = buf; safe(el.callback, el.text); safe(el.changed, el.text) end,
                    onCommit = function(buf)
                        if el.finished then el.text = buf; safe(el.callback, el.text); safe(el.changed, el.text) else el.text = buf end
                        if el.clearOnFocusLost then el.text = "" end
                    end }
            end
            local f = State.Focused
            local cc = clickCaret(f.buf)
            if f.lastClick and (tick() - f.lastClick) < 0.35 then
                f.sel = wordBound(f.buf, cc, -1); f.caret = wordBound(f.buf, cc, 1); f.dragAnchor = nil
            else
                f.caret = cc; f.sel = nil; f.dragAnchor = cc
            end
            f.lastClick = tick()
        elseif focused and Input.down and not Input.clicked and State.Focused.dragAnchor then
            local cc = clickCaret(State.Focused.buf)
            State.Focused.caret = cc
            State.Focused.sel = (cc ~= State.Focused.dragAnchor) and State.Focused.dragAnchor or nil
        elseif focused and Input.clicked and not bHover then
            blurField()
        end
    end
end

local function renderOverlay(dt)
    local ov = State.Overlay
    if not ov then return false end
    local Z = 120

    if ov.kind == "dropdown" then
        local el = ov.el
        local function disp(v) if el.displayer then return tostring(el.displayer(v)) end return tostring(v) end
        local opts = el.options
        local filtered = opts
        if el.searchable and el.searchText ~= "" then
            filtered = {}
            local q = el.searchText:lower()
            for _, o in ipairs(opts) do if disp(o):lower():find(q, 1, true) then filtered[#filtered + 1] = o end end
        end
        local rowH = 28
        local pad = 4
        local searchH = el.searchable and 28 or 0
        local visN = math.min(#filtered, el.maxItems or 6)
        local needBar = #filtered > visN
        local barW = needBar and 6 or 0
        local listH = math.max(rowH, visN * rowH)
        local panelW = ov.w
        local panelH = pad * 2 + searchH + listH
        local _, vhd = getViewport()
        ov.y = ov.belowY or ov.y
        if ov.boxTop and ov.y + panelH > vhd - 8 then ov.y = ov.boxTop - panelH - 4 end
        if ov.y < 8 then ov.y = 8 end
        local maxScroll = math.max(0, #filtered - visN)
        el.scroll = clamp(el.scroll or 0, 0, maxScroll)

        ov.anim = ov.anim or newSpring(0, 24)
        ov.rowHover = ov.rowHover or {}
        ov.anim.goal = ov.closing and 0 or 1
        local a = ov.anim.goal
        if ov.closing and a < 0.04 then
            if State.Focused and State.Focused.owner == el then State.Focused = nil end
            State.Overlay = nil; return false
        end

        if ShadowOn then rect("ov.sh", ov.x - 3, ov.y - 3, panelW + 6, panelH + 6, Color3.new(0, 0, 0), 0.28 * a, Z - 1, 8) end
        rect("ov.bg", ov.x, ov.y, panelW, panelH, Theme.OverlayBg, OP.Overlay * a, Z, 5)
        outline("ov.bd", ov.x, ov.y, panelW, panelH, Theme.OverlayBorder, 0.7 * a, Z + 1, 5)

        if el.searchable then
            local sbx, sby, sbw, sbh = ov.x + 4, ov.y + 4, panelW - 8, 22
            if ov.focusSearch then
                ov.focusSearch = nil
                State.Focused = { owner = el, id = "search", buf = el.searchText, numeric = false, live = true, caret = #el.searchText,
                    onType = function(buf) el.searchText = buf; el.scroll = 0 end,
                    onCommit = function(buf) el.searchText = buf; el.scroll = 0 end }
            end
            local searching = State.Focused and State.Focused.owner == el
            rect("ov.sb", sbx, sby, sbw, sbh, Theme.Control, searching and 0.95 or OP.Control, Z + 2, 4)
            outline("ov.sbd", sbx, sby, sbw, sbh, searching and Theme.Accent or Theme.ElementBorder, 0.6 * a, Z + 3, 4)
            local stext = el.searchText
            if stext == "" and not searching then
                text("ov.sbt", el.searchPlaceholder, sbx + 8, sby + 4, 12, Theme.SubText, Z + 4, false, a)
            else
                local cpos = (searching and State.Focused.caret) or 0
                local blink = searching and math.floor(tick() * 2) % 2 == 0
                local vis, sselX, sselW = fieldLayout(stext, cpos, searching and State.Focused.sel, 12, sbw - 16, blink)
                if sselW > 0 then rect("ov.ssel", sbx + 8 + sselX, sby + 3, sselW, 16, Theme.Accent, 0.30 * a, Z + 3, 1) end
                text("ov.sbt", vis, sbx + 8, sby + 4, 12, Theme.Text, Z + 4, false, a)
            end
            if not ov.closing and Input.clicked and inBounds(sbx, sby, sbw, sbh) then
                State.Focused = { owner = el, id = "search", buf = el.searchText, numeric = false, live = true, caret = #el.searchText,
                    onType = function(buf) el.searchText = buf; el.scroll = 0 end,
                    onCommit = function(buf) el.searchText = buf; el.scroll = 0 end }
            end
        end

        local listTop = ov.y + pad + searchH
        for i = 1, visN do
            local opt = filtered[i + el.scroll]
            if opt ~= nil then
                local ry = listTop + (i - 1) * rowH
                local rHover = inBounds(ov.x, ry, panelW - barW, rowH) and not ov.closing
                local selected = el.multi and el.value[opt] or (not el.multi and el.value == opt)
                ov.rowHover[i] = ov.rowHover[i] or newSpring(0, 18)
                ov.rowHover[i].goal = rHover and 1 or 0
                local rh = springStep(ov.rowHover[i], dt)
                local hl = selected and math.max(rh, 0.8) or rh
                rect("ov.r" .. i, ov.x + 2, ry, panelW - 4 - barW, rowH - 2, Theme.TabHighlight, 0.14 * hl * a, Z + 2, 4)
                text("ov.t" .. i, disp(opt), ov.x + 12, ry + 7, 12, Theme.Text, Z + 3, false, a)
                if selected then
                    local mh = 14
                    rect("ov.m" .. i, ov.x + 5, ry + math.floor((rowH - 2 - mh) / 2), 3, mh, Theme.Accent, a, Z + 3, 2)
                end
                if rHover and Input.clicked then
                    if el.multi then
                        el.value[opt] = (not el.value[opt]) or nil
                        safe(el.callback, el.value); safe(el.changed, el.value)
                    else
                        if el.allowNull and el.value == opt then el.value = nil else el.value = opt end
                        safe(el.callback, el.value); safe(el.changed, el.value)
                        ov.closing = true
                    end
                end
            end
        end
        if visN == 0 then
            text("ov.t1", "No results", ov.x + 10, listTop + 7, 12, Theme.SubText, Z + 3, false, a)
        end

        if needBar then
            local trackX = ov.x + panelW - barW
            local thumbH = math.max(20, listH * visN / #filtered)
            local thumbY = listTop + (el.scroll / math.max(1, maxScroll)) * (listH - thumbH)
            rect("ov.sbtk", trackX, listTop, barW, listH, Theme.OverlayBorder, 0.5 * a, Z + 2, 2)
            rect("ov.sbth", trackX, thumbY, barW, thumbH, Theme.TabHighlight, 0.6 * a, Z + 3, 2)
            if Input.down and (ov.dragBar or (Input.clicked and inBounds(trackX, listTop, barW, listH))) then
                ov.dragBar = true
                local f = clamp((Input.my - listTop - thumbH / 2) / math.max(1, listH - thumbH), 0, 1)
                el.scroll = math.floor(f * maxScroll + 0.5)
            elseif not Input.down then
                ov.dragBar = false
            end
        end

        if Input.clicked and not ov.closing and not inBounds(ov.x, ov.y, panelW, panelH) then ov.closing = true end
        return true

    elseif ov.kind == "kbmode" then
        local el = ov.el
        local modes = { "Always", "Toggle", "Hold" }
        local rowH, pad = 26, 4
        local panelW = math.max(ov.w, 90)
        local panelH = pad * 2 + #modes * rowH
        local _, vhd = getViewport()
        if ov.y + panelH > vhd - 8 then ov.y = ov.y - panelH - 38 end
        ov.anim = ov.anim or newSpring(0, 24)
        ov.rowHover = ov.rowHover or {}
        ov.anim.goal = ov.closing and 0 or 1
        local a = springStep(ov.anim, dt)
        if ov.closing and a < 0.04 then State.Overlay = nil; return true end
        if ShadowOn then rect("ov.sh", ov.x - 3, ov.y - 3, panelW + 6, panelH + 6, Color3.new(0, 0, 0), 0.28 * a, Z - 1, 8) end
        rect("ov.bg", ov.x, ov.y, panelW, panelH, Theme.OverlayBg, OP.Overlay * a, Z, 5)
        outline("ov.bd", ov.x, ov.y, panelW, panelH, Theme.OverlayBorder, 0.7 * a, Z + 1, 5)
        for i, m in ipairs(modes) do
            local ry = ov.y + pad + (i - 1) * rowH
            local rHover = inBounds(ov.x, ry, panelW, rowH) and not ov.closing
            local selected = el.mode == m
            ov.rowHover[i] = ov.rowHover[i] or newSpring(0, 18)
            ov.rowHover[i].goal = rHover and 1 or 0
            local rh = springStep(ov.rowHover[i], dt)
            local hl = selected and math.max(rh, 0.8) or rh
            rect("ov.r" .. i, ov.x + 2, ry, panelW - 4, rowH - 2, Theme.TabHighlight, 0.14 * hl * a, Z + 2, 4)
            text("ov.t" .. i, m, ov.x + 12, ry + 6, 12, Theme.Text, Z + 3, false, a)
            if selected then rect("ov.m" .. i, ov.x + 5, ry + math.floor((rowH - 2 - 14) / 2), 3, 14, Theme.Accent, a, Z + 3, 2) end
            if rHover and Input.clicked then
                el.mode = m
                el.toggled = false
                ov.closing = true
            end
        end
        if (Input.clicked or Input.rclicked) and not ov.closing and not inBounds(ov.x, ov.y, panelW, panelH) then ov.closing = true end
        return true

    elseif ov.kind == "colorpicker" then
        local el = ov.el
        local pad, sv, hueW, svN = 10, 120, 14, 50
        local hasA = el.hasAlpha
        local alphaW = 14
        local fieldH = 22
        local panelW = pad + sv + 8 + hueW + (hasA and (8 + alphaW) or 0) + pad
        local innerW = panelW - pad * 2
        local panelH = pad + sv + 8 + fieldH + 6 + fieldH + pad
        local _, vh = getViewport()
        local px = clamp(ov.ax - panelW, State.Win.x + 4, State.Win.x + State.Win.w - panelW - 4)
        local py = clamp(ov.ay, 8, math.max(8, vh - panelH - 8))
        local svx, svy = px + pad, py + pad
        local hx = svx + sv + 8
        local axx = hx + hueW + 8
        local fieldsY = svy + sv + 8
        local rgbY = fieldsY + fieldH + 6

        if ShadowOn then rect("ov.sh", px - 3, py - 3, panelW + 6, panelH + 6, Color3.new(0, 0, 0), 0.30, Z - 1, 8) end
        rect("ov.bg", px, py, panelW, panelH, Theme.OverlayBg, OP.Overlay, Z, 5)
        outline("ov.bd", px, py, panelW, panelH, Theme.OverlayBorder, 0.7, Z + 1, 5)

        local prevDrag = ov.drag
        if Input.down then
            if Input.clicked and inBounds(svx, svy, sv, sv) then ov.drag = "sv"
            elseif Input.clicked and inBounds(hx, svy, hueW, sv) then ov.drag = "hue"
            elseif hasA and Input.clicked and inBounds(axx, svy, alphaW, sv) then ov.drag = "alpha" end
        else
            ov.drag = nil
        end
        if prevDrag and not ov.drag and not el.updateOnChange then safe(el.callback, el.value); safe(el.changed, el.value) end
        if ov.drag and State.Focused and State.Focused.owner == el then State.Focused = nil end
        if ov.drag == "sv" then
            el.s = clamp((Input.mx - svx) / sv, 0, 1)
            el.v = 1 - clamp((Input.my - svy) / sv, 0, 1)
        elseif ov.drag == "hue" then
            el.h = clamp((Input.my - svy) / sv, 0, 1)
        elseif ov.drag == "alpha" then
            el.alpha = 1 - clamp((Input.my - svy) / sv, 0, 1)
        end
        if ov.drag then
            el.value = Color3.fromHSV(el.h, el.s, el.v)
            if el.updateOnChange then safe(el.callback, el.value); safe(el.changed, el.value) end
        end

        local svMap, hueMap, alphaMap = MapCache.sat, MapCache.hue, MapCache.alpha
        if svMap then
            rect("ov.svbg", svx, svy, sv, sv, Color3.fromHSV(el.h, 1, 1), 1, Z + 2, 4)
            image("ov.svimg", svMap, svx, svy, sv, sv, 1, Z + 3, 4)
        else
            local cell = sv / svN
            local k = 0
            for gx = 0, svN - 1 do
                for gy = 0, svN - 1 do
                    k = k + 1
                    rect("ov.sv" .. k, math.floor(svx + gx * cell), math.floor(svy + gy * cell), math.ceil(cell), math.ceil(cell),
                        Color3.fromHSV(el.h, (gx + 0.5) / svN, 1 - (gy + 0.5) / svN), 1, Z + 2, 0)
                end
            end
        end
        if hueMap then
            image("ov.huimg", hueMap, hx, svy, hueW, sv, 1, Z + 2, 4)
        else
            local hcN = 100
            local hcell = sv / hcN
            for i = 0, hcN - 1 do
                rect("ov.hu" .. i, hx, math.floor(svy + i * hcell), hueW, math.ceil(hcell), Color3.fromHSV(i / hcN, 1, 1), 1, Z + 2, 0)
            end
        end
        local scx, scy = svx + el.s * sv, svy + (1 - el.v) * sv
        circle("ov.svc0", scx, scy, 8, Color3.new(0, 0, 0), 0.35, Z + 4)
        circle("ov.svc1", scx, scy, 7, Color3.fromRGB(255, 255, 255), 1, Z + 5)
        circle("ov.svc2", scx, scy, 5, Color3.fromHSV(el.h, el.s, el.v), 1, Z + 6)
        local huy = math.floor(svy + el.h * sv + 0.5)
        rect("ov.huc0", hx - 3, huy - 3, hueW + 6, 6, Color3.new(0, 0, 0), 0.35, Z + 4, 3)
        rect("ov.huc", hx - 2, huy - 2, hueW + 4, 4, Color3.fromRGB(255, 255, 255), 1, Z + 5, 2)
        if hasA then
            if alphaMap then
                rect("ov.abg", axx, svy, alphaW, sv, el.value, 1, Z + 2, 4)
                image("ov.aimg", alphaMap, axx, svy, alphaW, sv, 1, Z + 3, 4)
            else
                local aN = 100
                local acell = sv / aN
                local aBack = Color3.fromRGB(48, 48, 48)
                for i = 0, aN - 1 do
                    local av = 1 - i / (aN - 1)
                    rect("ov.a" .. i, axx, math.floor(svy + i * acell), alphaW, math.ceil(acell) + 1, lerpColor(aBack, el.value, av), 1, Z + 2, 0)
                end
            end
            local ay = math.floor(svy + (1 - el.alpha) * sv + 0.5)
            rect("ov.ac0", axx - 3, ay - 3, alphaW + 6, 6, Color3.new(0, 0, 0), 0.35, Z + 4, 3)
            rect("ov.ac", axx - 2, ay - 2, alphaW + 4, 4, Color3.fromRGB(255, 255, 255), 1, Z + 5, 2)
        end

        local c = el.value
        local cr, cg, cb = math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
        local hexStr = string.format("#%02X%02X%02X", cr, cg, cb)
        local function fieldFocused(id) return State.Focused and State.Focused.owner == el and State.Focused.id == id end
        local function focusField(id, seed, onCommit)
            if State.Focused and State.Focused.owner == el and State.Focused.onCommit then State.Focused.onCommit(State.Focused.buf) end
            State.Focused = { owner = el, id = id, buf = seed, numeric = (id ~= "hex"), live = false, onCommit = onCommit }
        end
        local function drawField(fx, fy, fw, id, valStr, onCommit)
            local foc = fieldFocused(id)
            rect("ov.f_" .. id, fx, fy, fw, fieldH, Theme.Control, foc and 0.95 or OP.Control, Z + 3, 4)
            outline("ov.fd_" .. id, fx, fy, fw, fieldH, foc and Theme.Accent or Theme.ElementBorder, 0.6, Z + 4, 4)
            if foc then
                local blink = math.floor(tick() * 2) % 2 == 0
                local vis, fselX, fselW = fieldLayout(State.Focused.buf, State.Focused.caret, State.Focused.sel, 12, fw - 12, blink)
                if fselW > 0 then rect("ov.fs_" .. id, fx + 6 + fselX, fy + 3, fselW, 16, Theme.Accent, 0.30, Z + 4, 1) end
                text("ov.ft_" .. id, vis, fx + 6, fy + 4, 12, Theme.Text, Z + 5)
            else
                text("ov.ft_" .. id, valStr, fx + 6, fy + 4, 12, Theme.Text, Z + 5)
            end
            if not foc and Input.clicked and inBounds(fx, fy, fw, fieldH) then focusField(id, valStr, onCommit) end
        end

        drawField(px + pad, fieldsY, innerW, "hex", hexStr, function(buf)
            local ok, col = pcall(Color3.fromHex, (buf:gsub("%s", "")))
            if ok and col then el.value = col; el.h, el.s, el.v = rgbToHsv(col); safe(el.callback, el.value); safe(el.changed, el.value) end
        end)
        local nF = hasA and 4 or 3
        local fw = math.floor((innerW - (nF - 1) * 6) / nF)
        local fx0 = px + pad
        drawField(fx0, rgbY, fw, "r", tostring(cr), function(buf) local n = tonumber(buf); if n then n = clamp(math.floor(n), 0, 255); local col = Color3.fromRGB(n, cg, cb); el.value = col; el.h, el.s, el.v = rgbToHsv(col); safe(el.callback, el.value); safe(el.changed, el.value) end end)
        drawField(fx0 + (fw + 6), rgbY, fw, "g", tostring(cg), function(buf) local n = tonumber(buf); if n then n = clamp(math.floor(n), 0, 255); local col = Color3.fromRGB(cr, n, cb); el.value = col; el.h, el.s, el.v = rgbToHsv(col); safe(el.callback, el.value); safe(el.changed, el.value) end end)
        drawField(fx0 + (fw + 6) * 2, rgbY, fw, "b", tostring(cb), function(buf) local n = tonumber(buf); if n then n = clamp(math.floor(n), 0, 255); local col = Color3.fromRGB(cr, cg, n); el.value = col; el.h, el.s, el.v = rgbToHsv(col); safe(el.callback, el.value); safe(el.changed, el.value) end end)
        if hasA then
            drawField(fx0 + (fw + 6) * 3, rgbY, fw, "a", tostring(math.floor(el.alpha * 100 + 0.5)), function(buf) local n = tonumber(buf); if n then el.alpha = clamp(n / 100, 0, 1); safe(el.callback, el.value); safe(el.changed, el.value) end end)
        end

        local function closePicker() if State.Focused and State.Focused.owner == el then State.Focused = nil end; State.Overlay = nil end
        if Input.clicked and not ov.drag and not inBounds(px, py, panelW, panelH) then closePicker() end
        return true
    end

    return false
end

local function pollKeybinds(ck)
    if State.KBListening then
        local el = State.KBListening
        if not State.KBListenedFlag then State.KBMB1Armed = false; State.KBListenedFlag = true end
        if not ismouse1pressed() then State.KBMB1Armed = true end
        if State.KBMB1Armed and Input.clicked then
            el.key = 0x01; el.keyName = KeyName[0x01] or "MB1"; State.KBListening = nil
            safe(el.changedCallback, el.keyName)
            safe(el.changed, el.keyName)
            return
        end
        for _, vk in ipairs(ScanList) do
            if vk ~= 0x01 and ck(vk) then
                if vk == 0x1B then
                    State.KBListening = nil
                elseif vk == 0x2E then
                    el.key = nil; el.keyName = "None"; State.KBListening = nil
                    safe(el.changedCallback, nil)
                    safe(el.changed, "None")
                else
                    el.key = vk; el.keyName = KeyName[vk] or tostring(vk); State.KBListening = nil
                    safe(el.changedCallback, el.keyName)
                    safe(el.changed, el.keyName)
                end
                break
            end
        end
        return
    end
    State.KBListenedFlag = false
    for _, el in ipairs(AllKeybinds) do
        if el.key and ((el.key == 0x01 and Input.clicked) or (el.key ~= 0x01 and ck(el.key))) then
            if el.mode == "Toggle" then el:DoClick() end
        end
    end
end

local Clipboard = ""
local function selBounds(f)
    if not f.sel or f.sel == f.caret then return nil end
    return math.min(f.sel, f.caret), math.max(f.sel, f.caret)
end
local function deleteSel(f)
    local lo, hi = selBounds(f)
    if not lo then return false end
    f.buf = f.buf:sub(1, lo) .. f.buf:sub(hi + 1)
    f.caret = lo; f.sel = nil
    return true
end
local function copySel(f)
    local lo, hi = selBounds(f)
    if not lo then return false end
    Clipboard = f.buf:sub(lo + 1, hi)
    pcall(function() setclipboard(Clipboard) end)
    return true
end
function wordBound(buf, pos, dir)
    local n = #buf
    if dir < 0 then
        local i = pos
        while i > 0 and buf:sub(i, i):match("%s") do i = i - 1 end
        while i > 0 and not buf:sub(i, i):match("%s") do i = i - 1 end
        return i
    end
    local i = pos
    while i < n and buf:sub(i + 1, i + 1):match("%s") do i = i + 1 end
    while i < n and not buf:sub(i + 1, i + 1):match("%s") do i = i + 1 end
    return i
end

local function pollTextInput(ck)
    local f = State.Focused
    if not f then return end
    f.caret = math.max(0, math.min(f.caret or #f.buf, #f.buf))
    if ck(0x0D) then
        if f.onCommit then f.onCommit(f.buf) end
        State.Focused = nil
        return
    end
    if ck(0x1B) then State.Focused = nil; return end
    local changed = false
    local ctrl = iskeypressed(0x11) or iskeypressed(0xA2) or iskeypressed(0xA3)
    local shift = iskeypressed(0x10) or iskeypressed(0xA0) or iskeypressed(0xA1)
    local function moveCaret(to)
        to = math.max(0, math.min(to, #f.buf))
        if shift then f.sel = f.sel or f.caret else f.sel = nil end
        f.caret = to
    end

    if ctrl and ck(0x41) then f.sel = 0; f.caret = #f.buf end
    if ctrl and ck(0x43) then copySel(f) end
    if ctrl and ck(0x58) then if copySel(f) then deleteSel(f); changed = true end end

    if ck(0x25) then
        if ctrl then moveCaret(wordBound(f.buf, f.caret, -1))
        else local lo = selBounds(f); if lo and not shift then f.caret = lo; f.sel = nil else moveCaret(f.caret - 1) end end
    end
    if ck(0x27) then
        if ctrl then moveCaret(wordBound(f.buf, f.caret, 1))
        else local lo, hi = selBounds(f); if hi and not shift then f.caret = hi; f.sel = nil else moveCaret(f.caret + 1) end end
    end
    if ck(0x24) then moveCaret(0) end
    if ck(0x23) then moveCaret(#f.buf) end

    if ck(0x08) then
        if deleteSel(f) then changed = true
        elseif f.caret > 0 then f.buf = f.buf:sub(1, f.caret - 1) .. f.buf:sub(f.caret + 1); f.caret = f.caret - 1; changed = true end
    end
    if ck(0x2E) then
        if deleteSel(f) then changed = true
        elseif f.caret < #f.buf then f.buf = f.buf:sub(1, f.caret) .. f.buf:sub(f.caret + 2); changed = true end
    end

    if not ctrl then
        for _, vk in ipairs(CharScanList) do
            if ck(vk) then
                local m = CharMap[vk]
                local chr = m and (shift and m[2] or m[1])
                if chr and (not f.numeric or chr:match("[%d%.%-]")) then
                    deleteSel(f)
                    if not f.maxLength or #f.buf < f.maxLength then
                        f.buf = f.buf:sub(1, f.caret) .. chr .. f.buf:sub(f.caret + 1)
                        f.caret = f.caret + 1
                        changed = true
                    end
                end
            end
        end
    end
    if changed and f.live and f.onType then f.onType(f.buf) end
end

local function clipX(poly, edge, keepRight)
    local out, n = {}, #poly
    for i = 1, n do
        local a, b = poly[i], poly[i % n + 1]
        local ain = keepRight and a[1] >= edge or (not keepRight and a[1] <= edge)
        local bin = keepRight and b[1] >= edge or (not keepRight and b[1] <= edge)
        if ain then out[#out + 1] = a end
        if ain ~= bin then
            local t = (edge - a[1]) / (b[1] - a[1])
            out[#out + 1] = { edge, a[2] + (b[2] - a[2]) * t }
        end
    end
    return out
end
local function roundedOutline(L, T, R, B, r)
    local pts, seg = {}, 6
    local corners = { { R - r, T + r, -math.pi / 2 }, { R - r, B - r, 0 }, { L + r, B - r, math.pi / 2 }, { L + r, T + r, math.pi } }
    for _, c in ipairs(corners) do
        for i = 0, seg do
            local a = c[3] + (i / seg) * (math.pi / 2)
            pts[#pts + 1] = { c[1] + math.cos(a) * r, c[2] + math.sin(a) * r }
        end
    end
    return pts
end
local function clipConvex(poly, clip, cx0, cy0)
    local n = #clip
    for i = 1, n do
        if #poly < 3 then return poly end
        local a, b = clip[i], clip[i % n + 1]
        local ex, ey = b[1] - a[1], b[2] - a[2]
        local function side(p) return ex * (p[2] - a[2]) - ey * (p[1] - a[1]) end
        local ref = side({ cx0, cy0 })
        local out, m = {}, #poly
        for j = 1, m do
            local p, q = poly[j], poly[j % m + 1]
            local s1, s2 = side(p), side(q)
            local pin, qin = s1 * ref >= 0, s2 * ref >= 0
            if pin then out[#out + 1] = p end
            if pin ~= qin then
                local t = s1 / (s1 - s2)
                out[#out + 1] = { p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t }
            end
        end
        poly = out
    end
    return poly
end
local ShineClip = nil
local function shineBand(idp, L, T, R, B, cx, w, slant, color, alpha, z)
    local poly = { { cx - w / 2 + slant, T }, { cx + w / 2 + slant, T }, { cx + w / 2, B }, { cx - w / 2, B } }
    if ShineClip then
        poly = clipConvex(poly, ShineClip, (L + R) / 2, (T + B) / 2)
    else
        poly = clipX(poly, L, true)
        if #poly >= 3 then poly = clipX(poly, R, false) end
    end
    for i = 2, #poly - 1 do
        local p1, p2, p3 = poly[1], poly[i], poly[i + 1]
        Draw(idp .. (i - 1), "Triangle", { Filled = true, Color = color, Transparency = alpha * RenderFade, ZIndex = z,
            PointA = Vector2.new(p1[1], p1[2]), PointB = Vector2.new(p2[1], p2[2]), PointC = Vector2.new(p3[1], p3[2]) })
    end
end
local SHINE_LAYERS = {}
for i = 1, 12 do
    local t = (i - 1) / 11
    SHINE_LAYERS[i] = { 230 * (1 - t) ^ 1.6 + 6, 0.010 + 0.010 * t, t }
end
local White = Color3.new(1, 1, 1)
local function shinePass(idp, L, T, R, B, cx, slant, col, strength, z)
    for li, layer in ipairs(SHINE_LAYERS) do
        local c = lerpColor(col, White, layer[3] ^ 2 * 0.85)
        shineBand(idp .. li .. "_", L, T, R, B, cx, layer[1], slant, c, layer[2] * strength, z)
    end
end
local GLINT = { { 140, 0.10 }, { 70, 0.18 }, { 26, 0.35 }, { 8, 0.6 } }
local function edgePath(L, R, y, r, top)
    local pts, seg = {}, 5
    local cy = top and (y + r) or (y - r)
    local a0, a1, b0, b1
    if top then
        a0, a1, b0, b1 = math.pi, math.pi * 1.5, math.pi * 1.5, math.pi * 2
    else
        a0, a1, b0, b1 = math.pi, math.pi * 0.5, math.pi * 0.5, 0
    end
    for i = 0, seg do
        local a = a0 + (a1 - a0) * i / seg
        pts[#pts + 1] = { L + r + math.cos(a) * r, cy + math.sin(a) * r }
    end
    for i = 0, seg do
        local a = b0 + (b1 - b0) * i / seg
        pts[#pts + 1] = { R - r + math.cos(a) * r, cy + math.sin(a) * r }
    end
    return pts
end
local function edgeGlint(idp, path, x, col, strength, z)
    for gi, g in ipairs(GLINT) do
        local x1, x2 = x - g[1] / 2, x + g[1] / 2
        local c = lerpColor(col, White, gi / #GLINT * 0.8)
        local a = g[2] * strength * RenderFade
        for si = 1, #path - 1 do
            local p, q = path[si], path[si + 1]
            local lo, hi = math.min(p[1], q[1]), math.max(p[1], q[1])
            if hi >= x1 and lo <= x2 then
                local t0, t1 = 0, 1
                if q[1] ~= p[1] then
                    t0 = clamp((x1 - p[1]) / (q[1] - p[1]), 0, 1)
                    t1 = clamp((x2 - p[1]) / (q[1] - p[1]), 0, 1)
                    if t0 > t1 then t0, t1 = t1, t0 end
                end
                Draw(idp .. gi .. "_" .. si, "Line", {
                    From = Vector2.new(p[1] + (q[1] - p[1]) * t0, p[2] + (q[2] - p[2]) * t0),
                    To = Vector2.new(p[1] + (q[1] - p[1]) * t1, p[2] + (q[2] - p[2]) * t1),
                    Thickness = 1, Color = c, Transparency = a, ZIndex = z })
            end
        end
    end
end
local function renderShine(win)
    local period, travel = UI.ShinePeriod or 7, UI.ShineTravel or 2.6
    local ph = tick() % period
    if ph > travel + 0.6 then return end
    AnimActive = true
    local L, T, R, B = win.x + 1, win.y + 1, win.x + win.w - 1, win.y + win.h - 1
    ShineClip = roundedOutline(L, T, R, B, 8)
    local slant = (B - T) * 0.42
    local span = R - L + 520 + slant
    local col = UI.ShineColor or Theme.Accent
    local strength = UI.ShineStrength or 1
    for pass, cfg in ipairs({ { 0, 1 }, { 0.35, 0.45 } }) do
        local t = (ph - cfg[1]) / travel
        if t >= 0 and t <= 1 then
            local e = t * t * (3 - 2 * t)
            local cx = L - 260 - slant + span * e
            local f = math.min(1, t / 0.15, (1 - t) / 0.15) * cfg[2] * strength
            shinePass("win.sh" .. pass .. "_", L, T, R, B, cx, slant, col, f, 59)
            edgeGlint("win.gt" .. pass .. "_", edgePath(win.x, win.x + win.w, win.y, 8, true), cx + slant, col, f, 63)
            edgeGlint("win.gb" .. pass .. "_", edgePath(win.x, win.x + win.w, win.y + win.h, 8, false), cx, col, f, 63)
        end
    end
end

local NoEls = {}
local function groupEls(g)
    if g.collapsible and not g.open then return NoEls end
    return g.elements
end

local SearchTab = { name = "Search", groups = { { elements = {} } }, scroll = 0 }
local searchQ, searchT = nil, 0
local function searchTab(q)
    q = q:lower()
    if q ~= searchQ or tick() - searchT > 0.5 then
        if q ~= searchQ then SearchTab.scroll = 0 end
        searchQ, searchT = q, tick()
        local out = {}
        local function scan(list)
            for _, el in ipairs(list) do
                if el.kind == "columns" then
                    for _, col in ipairs(el.cols) do scan(col.elements) end
                elseif el.kind ~= "divider" and el.kind ~= "space" and el.kind ~= "image" and el.kind ~= "buttonrow" then
                    local t = (tostring(el.title or "") .. "\n" .. tostring(el.desc or "")):lower()
                    if t:find(q, 1, true) then out[#out + 1] = el end
                end
            end
        end
        for _, t in ipairs(Tabs) do
            for _, g in ipairs(t.groups) do scan(g.elements) end
        end
        SearchTab.groups[1].elements = out
        SearchTab.name = #out > 0 and ("Search (" .. #out .. ")") or "No results"
    end
    return SearchTab
end

local AvatarData, AvatarLoading = nil, false
local function loadAvatar()
    if AvatarData or AvatarLoading then return end
    AvatarLoading = true
    local uid = 0
    pcall(function() uid = LocalPlayer.UserId end)
    local disk = cacheRead("avatar", uid)
    if disk then AvatarData = disk; return end
    task.spawn(function()
        task.wait()
        local ok, js = pcall(function()
            return offline("https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=" .. uid .. "&size=48x48&format=Png&isCircular=false")
        end)
        local url = ok and type(js) == "string" and js:match('"imageUrl"%s*:%s*"([^"]+)"')
        if url then
            local ok2, data = pcall(function() return offline(url) end)
            if ok2 and type(data) == "string" and #data > 32 then
                AvatarData = data
                cacheWrite("avatar", uid, data)
            end
        end
    end)
end

local function renderWindow(dt)
    local win = State.Win

    if State.WinAnim and not State.Drag and not State.Resizing then
        local t = State.WinTarget
        local s = 1 - math.exp(-13 * dt)
        win.x = win.x + (t.x - win.x) * s
        win.y = win.y + (t.y - win.y) * s
        win.w = win.w + (t.w - win.w) * s
        win.h = win.h + (t.h - win.h) * s
        if math.abs(win.x - t.x) < 0.5 and math.abs(win.y - t.y) < 0.5 and math.abs(win.w - t.w) < 0.5 and math.abs(win.h - t.h) < 0.5 then
            win.x, win.y, win.w, win.h = t.x, t.y, t.w, t.h
            State.WinAnim = false
        end
    end

    local gripN = 14
    local gx, gy = win.x + win.w - gripN, win.y + win.h - gripN
    local vw,vh=getViewport()
    if not Input.down then
        State.Drag=false
        State.Resizing=false
    elseif Input.clicked and not State.Overlay and not State.Dialog then
        if inBounds(gx,gy,gripN,gripN) then
            State.Resizing=true
        elseif inBounds(win.x,win.y,win.w-120,TITLE_H) then
            local fraction=(Input.mx-win.x)/math.max(1,win.w)
            local dy=Input.my-win.y
            if State.Maximized then
                UI:Maximize(false)
                local target=State.WinTarget
                if target then win.w,win.h=target.w,target.h end
            end
            State.WinAnim=false
            State.Glide=nil
            State.Drag=true
            State.DragOff=Vector2.new(fraction*win.w,dy)
        end
    end
    if State.Drag or State.Resizing then H.menuUntil=tick()+0.035 end
    if State.Drag then
        win.x=math.floor(Input.mx-State.DragOff.X+0.5)
        win.y=math.floor(Input.my-State.DragOff.Y+0.5)
    elseif State.Resizing then
        win.w=clamp(math.floor(Input.mx-win.x),math.min(State.MinW,vw-win.x),vw-win.x)
        win.h=clamp(math.floor(Input.my-win.y),math.min(State.MinH,vh-win.y),vh-win.y)
    end
    if vw>0 and vh>0 then
        win.w,win.h=math.min(win.w,vw),math.min(win.h,vh)
        win.x=clamp(win.x,0,vw-win.w)
        win.y=clamp(win.y,0,vh-win.h)
    end
    gx,gy=win.x+win.w-gripN,win.y+win.h-gripN
    local gripHover = State.Resizing or inBounds(gx, gy, gripN, gripN)
    line("win.grip1", gx + 5, win.y + win.h - 3, win.x + win.w - 3, gy + 5, Theme.SubText, gripHover and 0.9 or 0.45, 62)
    line("win.grip2", gx + 9, win.y + win.h - 3, win.x + win.w - 3, gy + 9, Theme.SubText, gripHover and 0.9 or 0.45, 62)

    if ShadowOn then
        local SH = { 0.10, 0.07, 0.05, 0.03, 0.015 }
        for i = 1, 5 do
            local s = i * 4
            rect("win.sh" .. i, win.x - s, win.y - s + 6, win.w + s * 2, win.h + s * 2, Color3.new(0, 0, 0), SH[i], 9, 8 + s)
        end
    end
    rect("win.bd", win.x - 1, win.y - 1, win.w + 2, win.h + 2, Theme.WindowBorder, OP.Border, 10, 9)
    rect("win.bg", win.x, win.y, win.w, win.h, Theme.WindowBg, OP.Window, 11, 8)
    if UI.ShineSweep and not State.Lite then renderShine(win) end

    -- Select the tab before measuring and drawing its content.
    if Input.clicked and not State.Drag and not State.Resizing and not State.Overlay
       and not State.Dialog and not UI.SearchEl and not UI.UserInfoTop then
        local y0=win.y+TITLE_H+10
        for i=1,#Tabs do
            if inBounds(win.x+8,y0+(i-1)*36,RAIL_W-16,30) then
                State.ActiveTab=i
                State.Focused=nil
                State.TabCurtain.v=0
                State.ContentSlide.v=0
                break
            end
        end
    end
    local block = renderOverlay(dt)
    if State.Dialog then block = true end

    local cvy = win.y + TITLE_H + 1
    local cvh = win.h - TITLE_H - 1
    local viewBottom = cvy + cvh
    local tab = Tabs[State.ActiveTab]
    local searching = UI.SearchEl and (UI.SearchEl.text or "") ~= ""
    if searching then tab = searchTab(UI.SearchEl.text) end
    local tk = searching and "s" or ("t" .. State.ActiveTab)
    if tab then
        local topPad, gap = D(14, 10), D(8, 6)
        local hdrH = 38
        local cTop = cvy + hdrH
        local cvhEff = cvh - hdrH
        local pWrap = math.max(40, win.w - RAIL_W - 64)
        local totalH = topPad * 2
        for _, g in ipairs(tab.groups) do
            if g.title then totalH = totalH + D(34, 28) + gap end
            for _, el in ipairs(groupEls(g)) do
                if el.kind == "paragraph" and (el._wrapW ~= pWrap or el._wrapSrc ~= el.value) then
                    el.lines = wrapText(el.value, 12, pWrap)
                    el._wrapW = pWrap; el._wrapSrc = el.value
                end
                totalH = totalH + cardHeight(el) + gap
            end
        end
        totalH = totalH - gap
        local maxScroll = math.max(0, totalH - cvhEff)
        tab.scroll = clamp(tab.scroll or 0, 0, maxScroll)

        local barW = 0
        if maxScroll > 0 then
            barW = 6
            local barX = win.x + win.w - 8
            local trackY, trackH = cTop + 4, cvhEff - 8
            local thumbH = math.max(24, trackH * cvhEff / totalH)
            if Input.down and not block and not State.Resizing and (State.BarDrag or (Input.clicked and inBounds(barX - 3, cTop, 14, cvhEff))) then
                State.BarDrag = true
                local f = clamp((Input.my - trackY - thumbH / 2) / math.max(1, trackH - thumbH), 0, 1)
                tab.scroll = f * maxScroll
            elseif not Input.down then
                State.BarDrag = false
            end
            tab.scroll = clamp(tab.scroll, 0, maxScroll)
            local thumbY = trackY + (tab.scroll / maxScroll) * (trackH - thumbH)
            rect("win.sbtk", barX, trackY, barW, trackH, Theme.OverlayBorder, 0.4, 20, 2)
            rect("win.sbth", barX, thumbY, barW, thumbH, Theme.TabHighlight, 0.5, 21, 2)
        end

        local cx = win.x + RAIL_W + 14
        local cw = win.w - RAIL_W - 28 - (barW > 0 and 8 or 0)
        local cy = cTop + topPad - tab.scroll + State.ContentSlide.v
        local mouseInView = Input.mx > win.x + RAIL_W and Input.my > cTop and Input.my < viewBottom
        local idx = 0
        for _, g in ipairs(tab.groups) do
            if g.title then
                idx = idx + 1
                local hh = D(34, 28)
                if cy + hh > cTop and (cy < cTop or cy + hh <= viewBottom + 1) then
                    local hid = tk .. "g" .. idx
                    local hx = cx + 2
                    if g.iconData then image(hid .. "i", g.iconData, cx + 2, cy + D(7, 3), 18, 18, 0.85, 22); hx = cx + 26 end
                    text(hid, g.title, hx, cy + D(9, 5), 18, Theme.Text, 22)
                    if g.collapsible then
                        local hov = not block and mouseInView and inBounds(cx, cy, cw, hh)
                        local ic = g.open and TitleIcons.min or IconCache["chevron-right"]
                        if ic then
                            image(hid .. "c", ic, cx + cw - 22, cy + D(8, 4), 16, 16, hov and 1 or 0.6, 22)
                        else
                            text(hid .. "ct", g.open and "-" or "+", cx + cw - 14, cy + D(16, 13), 15, Theme.SubText, 22, true)
                        end
                        if hov and Input.clicked then g.open = not g.open end
                    end
                end
                cy = cy + hh + gap
            end
            for _, el in ipairs(groupEls(g)) do
                idx = idx + 1
                local hh = cardHeight(el)
                local top, bot = cy, cy + hh
                if bot > cTop and (top < cTop or bot <= viewBottom + 1) then
                    processEl(el, tk .. "e" .. idx, cx, cy, cw, hh, dt, 20, block or not mouseInView)
                end
                cy = cy + hh + gap
            end
        end

        rect("win.hdrmask", win.x + RAIL_W + 1, cvy, win.w - RAIL_W - 1, hdrH, Theme.WindowBg, OP.Window, 40, 0)
        text("win.tabhdr", tab.name, cx + 2, cvy + 4, 28, Theme.Text, 42)
    end

    springStep(State.TabCurtain, dt)
    springStep(State.ContentSlide, dt)
    if State.TabCurtain.v > 0.01 then
        rect("win.curtain", win.x + RAIL_W + 1, cvy, win.w - RAIL_W - 1, cvh, Theme.WindowBg, math.min(1, State.TabCurtain.v), 50, 0)
    end

    rect("win.tbmask", win.x, win.y, win.w, TITLE_H, Theme.WindowBg, OP.Window, 58, 8)
    text("win.title", UI.Title or "Fluent", win.x + 18, win.y + 13, 18, Theme.Title, 62)
    if UI.SubTitle and UI.SubTitle ~= "" then
        text("win.sub", UI.SubTitle, win.x + 18 + textW(UI.Title or "Fluent", 18) + 10, win.y + 18, 13, Theme.SubText, 62)
    end
    if UI.Tags and #UI.Tags > 0 then
        local tgx = win.x + 18 + textW(UI.Title or "Fluent", 18) + 10
        if UI.SubTitle and UI.SubTitle ~= "" then tgx = tgx + textW(UI.SubTitle, 13) + 10 end
        for i, tg in ipairs(UI.Tags) do
            local label = tostring(tg.Text or tg[1] or "")
            local col = tg.Color or Theme.Accent
            local pw = math.floor(textW(label, 11) + 14)
            rect("win.tag" .. i, tgx, win.y + 12, pw, 18, col, 0.22, 60, 9)
            outline("win.tagb" .. i, tgx, win.y + 12, pw, 18, col, 0.7, 61, 9)
            text("win.tagt" .. i, label, tgx + pw / 2, win.y + 21, 11, col, 62, true)
            tgx = tgx + pw + 6
        end
    end
    local mbW, mbH = 28, 22
    local mbX, mbY = win.x + win.w - 16 - mbW - 2 * (mbW + 6), win.y + 11
    local mbHover = not block and inBounds(mbX, mbY, mbW, mbH)
    rect("win.minbg", mbX, mbY, mbW, mbH, Theme.Control, mbHover and 0.6 or 0, 60, 5)
    local TB_IC = 14
    local tbOffX, tbOffY = math.floor((mbW - TB_IC) / 2), math.floor((mbH - TB_IC) / 2)
    if TitleIcons.min then
        image("win.minic", TitleIcons.min, mbX + tbOffX, mbY + tbOffY, TB_IC, TB_IC, mbHover and 1 or 0.85, 61)
    else
        line("win.min", mbX + 9, mbY + math.floor(mbH / 2), mbX + mbW - 9, mbY + math.floor(mbH / 2), Theme.Text, 0.9, 61)
    end
    if mbHover and Input.clicked then UI:Minimize() end
    local mxW = 28
    local mxX, mxY = mbX + mbW + 6, win.y + 11
    local mxHover = not block and inBounds(mxX, mxY, mxW, mbH)
    rect("win.maxbg", mxX, mxY, mxW, mbH, Theme.Control, mxHover and 0.6 or 0, 60, 5)
    local maxIcon = State.Maximized and TitleIcons.restore or TitleIcons.max
    if maxIcon then
        image("win.maxic", maxIcon, mxX + tbOffX, mxY + tbOffY, TB_IC, TB_IC, mxHover and 1 or 0.85, 61)
    else
        local icX, icY = mxX + 9, mxY + 6
        if State.Maximized then
            outline("win.max", icX, icY + 2, 8, 8, Theme.Text, 0.9, 61, 0)
            line("win.max2", icX + 2, icY, icX + 10, icY, Theme.Text, 0.9, 61)
            line("win.max3", icX + 10, icY, icX + 10, icY + 8, Theme.Text, 0.9, 61)
        else
            outline("win.max", icX, icY, 10, 10, Theme.Text, 0.9, 61, 0)
        end
    end
    if mxHover and Input.clicked then UI:Maximize() end
    local clW = 28
    local clX, clY = mxX + mxW + 6, win.y + 11
    local clHover = not block and inBounds(clX, clY, clW, mbH)
    rect("win.clsbg", clX, clY, clW, mbH, Theme.Control, clHover and 0.6 or 0, 60, 5)
    if TitleIcons.close then
        image("win.clsic", TitleIcons.close, clX + tbOffX, clY + tbOffY, TB_IC, TB_IC, clHover and 1 or 0.85, 61)
    else
        line("win.cls1", clX + 9, clY + 6, clX + 19, clY + 16, Theme.Text, 0.9, 61)
        line("win.cls2", clX + 19, clY + 6, clX + 9, clY + 16, Theme.Text, 0.9, 61)
    end
    if clHover and Input.clicked then
        State.Dialog = { title = "Unload interface", lines = { "Are you sure you want to unload the interface?" },
            buttons = { { Title = "Yes", Callback = function() UI:Destroy() end }, { Title = "No" } }, onClosing = {}, onClosed = {} }
    end
    line("win.tline", win.x, win.y + TITLE_H, win.x + win.w, win.y + TITLE_H, Theme.TitleBarLine, 0.5, 59)
    line("win.rline", win.x + RAIL_W, win.y + TITLE_H, win.x + RAIL_W, win.y + win.h, Theme.RailLine, OP.Rail, 59)
    local railTop = win.y + TITLE_H + 8
    if UI.SearchEl then
        processEl(UI.SearchEl, "win.srch", win.x + 8, railTop, RAIL_W - 16, 30, dt, 60, block)
        railTop = railTop + 38
    end
    if UI.UserInfo then
        loadAvatar()
        local uh = 44
        local ux, uw = win.x + 8, RAIL_W - 16
        local uy = UI.UserInfoTop and railTop or (win.y + win.h - uh - 8)
        if UI.UserInfoTop then railTop = railTop + uh + 8 end
        rect("win.ucard", ux, uy, uw, uh, Theme.TabHighlight, OP.TabActive, 60, 6)
        if AvatarData then
            image("win.uav", AvatarData, ux + 7, uy + 7, 30, 30, 1, 61, UI.ImageRounding and 15 or 0)
        else
            circle("win.uavp", ux + 22, uy + 22, 15, UI.UserInfoColor or Theme.Accent, 0.6, 61)
        end
        local uname = UI.UserInfoTitle
        if not uname then pcall(function() uname = LocalPlayer.DisplayName end) end
        if not uname then pcall(function() uname = LocalPlayer.Name end) end
        local usub = UI.UserInfoSubtitle
        if not usub then pcall(function() usub = "@" .. LocalPlayer.Name end) end
        text("win.uname", tostring(uname or "Player"), ux + 44, uy + 8, 13, Theme.Text, 61)
        text("win.usub", tostring(usub or ""), ux + 44, uy + 25, 11, Theme.SubText, 61)
    end
    local tabY0 = railTop + 2
    for i, t in ipairs(Tabs) do
        local ty = tabY0 + (i - 1) * 36
        local tx = win.x + 8
        local tw = RAIL_W - 16
        local active = (i == State.ActiveTab)
        local hovered = inBounds(tx, ty, tw, 30) and not block
        if hovered and Input.clicked and UI.SearchEl then UI.SearchEl.text = "" end
        if hovered and Input.clicked and not active then
            State.ActiveTab = i; State.Overlay = nil; State.Focused = nil; State.TabCurtain.v = 0
            State.ContentSlide.v = 0; State.ContentSlide.goal = 0
        end
        rect("tab.hl" .. i, tx, ty, tw, 30, Theme.TabHighlight, active and OP.TabActive or (hovered and (Input.down and OP.TabActive or OP.TabHover) or 0), 60, 6)
        local textX = tx + 14
        if t.icon then
            textX = tx + 36
            if t.iconData then image("tab.ic" .. i, t.iconData, tx + 12, ty + 7, 16, 16, active and 1 or 0.5, 61) end
        end
        text("tab.tx" .. i, t.name, textX, ty + 8, 13, active and Theme.TabTextActive or Theme.TabText, 61)
    end
    State.IndOff.goal = (State.ActiveTab - 1) * 36
    if not State.IndInit then State.IndOff.v = State.IndOff.goal; State.IndPrev = State.IndOff.v; State.IndInit = true end
    springStep(State.IndOff, dt)
    local indVel = math.abs(State.IndOff.v - (State.IndPrev or State.IndOff.v)) / math.max(dt, 1e-3)
    State.IndPrev = State.IndOff.v
    State.IndH.goal = 16
    springStep(State.IndH, dt)
    local ih = State.IndH.v
    rect("tab.ind", win.x + 8, tabY0 + State.IndOff.v + 7 + (16 - ih) / 2, 3, ih, Theme.Accent, 1, 61, 2)
end

local function renderNotifs(dt)
    if #Notifs == 0 then return end
    local vw, vh = State.Vw, State.Vh
    local margin, w, Z = 20, 310, 200
    local now = tick()
    local stackY = vh - margin
    for idx = #Notifs, 1, -1 do
        local n = Notifs[idx]
        if n.duration and not n.dying and (n.elapsed or 0) > n.duration then
            n.dying = true; n.diedAt = now; n.slide.goal = 1; n.alpha.goal = 0
        end
        if n.dying and (now - (n.diedAt or now)) > 0.4 then
            table.remove(Notifs, idx)
        else
            springStep(n.slide, dt); springStep(n.alpha, dt)
            local btnRow = (n.buttons and #n.buttons > 0) and 34 or 0
            local hasLines = #n.lines > 0 and not (#n.lines == 1 and n.lines[1] == "")
            local hh = 14 + 16 + (hasLines and (6 + #n.lines * 17) or 0) + (n.subLines and (4 + #n.subLines * 17) or 0) + 14 + btnRow
            stackY = stackY - hh
            if not n.ypos then n.ypos = newSpring(stackY, 14) end
            n.ypos.goal = stackY
            springStep(n.ypos, dt)
            if math.abs(n.ypos.v - stackY) < 0.5 then n.ypos.v = stackY end
            local x = vw - margin - w + n.slide.v * (w + margin + 8)
            local ny = math.floor(n.ypos.v + 0.5)
            local hovered = not n.dying and inBounds(x, ny, w, hh)
            if not hovered then n.elapsed = (n.elapsed or 0) + dt end
            local a = n.alpha.v
            local y = ny
            if ShadowOn then rect("nf.sh" .. n.id, x + 2, y + 3, w, hh, Color3.new(0, 0, 0), 0.16 * a, Z - 1, 8) end
            rect("nf.bg" .. n.id, x, y, w, hh, Theme.OverlayBg, OP.Overlay * a, Z, 8)
            outline("nf.bd" .. n.id, x, y, w, hh, Theme.OverlayBorder, 0.9 * a, Z + 1, 8)
            text("nf.t" .. n.id, n.title, x + 14, y + 14, 13, Theme.Text, Z + 2, false, a)
            local cx, cy = x + w - 30, y + 12
            local xHover = not n.dying and inBounds(cx - 2, cy - 2, 20, 20)
            local xi = TitleIcons.close
            if xi then
                image("nf.xi" .. n.id, xi, cx, cy, 16, 16, (xHover and 1 or 0.6) * a, Z + 3)
            else
                text("nf.x" .. n.id, "x", cx + 4, cy, 14, xHover and Theme.Text or Theme.SubText, Z + 3, false, a)
            end
            if not n.dying and Input.clicked and xHover then
                n.dying = true; n.diedAt = now; n.slide.goal = 1; n.alpha.goal = 0
            end
            local ly = y + 14 + 16 + 6
            if hasLines then
                for li, ln in ipairs(n.lines) do
                    text("nf.c" .. n.id .. "_" .. li, ln, x + 14, ly, 13, Theme.Text, Z + 2, false, a)
                    ly = ly + 17
                end
            end
            if n.subLines then
                ly = ly + 4
                for si, sl in ipairs(n.subLines) do
                    text("nf.s" .. n.id .. "_" .. si, sl, x + 14, ly, 13, Theme.SubText, Z + 2, false, a)
                    ly = ly + 17
                end
            end
            if n.buttons and #n.buttons > 0 then
                local bn = #n.buttons
                local bw2 = math.floor((w - 28 - (bn - 1) * 8) / bn)
                local byb = y + hh - 12 - 24
                for bi, b in ipairs(n.buttons) do
                    local bxb = x + 14 + (bi - 1) * (bw2 + 8)
                    local bHover = not n.dying and inBounds(bxb, byb, bw2, 24)
                    rect("nf.b" .. n.id .. "_" .. bi, bxb, byb, bw2, 24, (bi == 1) and Theme.Accent or Theme.Control, ((bi == 1) and 1 or (bHover and 0.95 or 0.9)) * a, Z + 2, 5)
                    local lbl = b.Title or "OK"
                    text("nf.bt" .. n.id .. "_" .. bi, lbl, bxb + bw2 / 2 - textW(lbl, 12) / 2, byb + 6, 12, (bi == 1) and Color3.fromRGB(15, 15, 15) or Theme.Text, Z + 3, false, a)
                    if bHover and Input.clicked then
                        safe(b.Callback)
                        n.dying = true; n.diedAt = now; n.slide.goal = 1; n.alpha.goal = 0
                    end
                end
            end
            stackY = stackY - 10
        end
    end
end

local function renderDialog(dt)
    local d = State.Dialog
    if not d then return end
    local vw, vh = State.Vw, State.Vh
    d.anim = d.anim or newSpring(0, 20)
    d.scale = d.scale or newSpring(1.1, 17)
    d.anim.goal = d.closing and 0 or 1
    d.scale.goal = d.closing and 1.1 or 1
    local a = springStep(d.anim, dt)
    local sc = springStep(d.scale, dt)
    if d.closing and not d.closingFired then
        d.closingFired = true
        for _, fn in ipairs(d.onClosing or {}) do safe(fn) end
    end
    if d.closing and a < 0.04 then
        for _, fn in ipairs(d.onClosed or {}) do safe(fn) end
        State.Dialog = nil; return
    end
    rect("dlg.bk", 0, 0, vw, vh, Color3.fromRGB(0, 0, 0), 0.25 * a, 145, 0)
    local maxW = math.min(620, math.max(300, vw - 120))
    local natural = textW(d.title, 15) + 36
    for seg in ((d.content or "") .. "\n"):gmatch("(.-)\n") do natural = math.max(natural, textW(seg, 12) + 36) end
    local baseW = clamp(natural, 300, maxW)
    local innerW = baseW - 36
    if d._wrapW ~= innerW then d.lines = wrapText(d.content or "", 12, innerW); d._wrapW = innerW end
    local bw = math.floor(baseW * sc)
    local bh = math.floor((16 + 24 + #d.lines * 16 + 18 + 36 + (d.input and 40 or 0)) * sc)
    local bx = math.floor((vw - bw) / 2)
    local by = math.floor((vh - bh) / 2)
    if ShadowOn then rect("dlg.sh", bx + 3, by + 6, bw, bh, Color3.new(0, 0, 0), 0.3 * a, 149, 8) end
    rect("dlg.bg", bx, by, bw, bh, Theme.OverlayBg, a, 150, 8)
    outline("dlg.bd", bx, by, bw, bh, Theme.OverlayBorder, 0.8 * a, 151, 8)
    text("dlg.t", d.title, bx + 18, by + 15, 15, Theme.Text, 152, false, a)
    local ly = by + 44
    for li, ln in ipairs(d.lines) do text("dlg.c" .. li, ln, bx + 18, ly, 12, Theme.SubText, 152, false, a); ly = ly + 16 end
    if d.input and not d.closing then processEl(d.input, "dlg.in", bx + 18, ly + 4, bw - 36, 30, dt, 152, false) end
    local nb = #d.buttons
    local pad = 18
    local btnW = math.floor((bw - pad * 2 - (nb - 1) * 10) / math.max(1, nb))
    local btnY = by + bh - pad - 28
    for i, b in ipairs(d.buttons) do
        local btnX = bx + pad + (i - 1) * (btnW + 10)
        local accent = (i == 1)
        local bHover = inBounds(btnX, btnY, btnW, 28)
        rect("dlg.btn" .. i, btnX, btnY, btnW, 28, accent and Theme.Accent or Theme.Control, (accent and 1 or (bHover and 0.95 or 0.9)) * a, 152, 5)
        outline("dlg.btb" .. i, btnX, btnY, btnW, 28, accent and Theme.Accent or Theme.OverlayBorder, 0.6 * a, 153, 5)
        local label = b.Title or "OK"
        text("dlg.btx" .. i, label, btnX + btnW / 2 - textW(label, 12) / 2, btnY + 8, 12, accent and Color3.fromRGB(15, 15, 15) or Theme.Text, 153, false, a)
        if bHover and Input.clicked and not d.closing then
            d.closing = true
            if d.input and State.Focused and State.Focused.owner == d.input then blurField() end
            safe(b.Callback, d.input and d.input.text or nil)
        end
    end
end

local function renderBubble(dt)
    local bp = State.BubblePos
    local title = UI.Title or "Menu"
    local hint = (State.MenuKeyName or "End") .. " to open"
    local ph = 40
    local pw = math.floor(46 + math.max(textW(title, 13), textW(hint, 11)) + 40)
    local vw, vh = getViewport()
    bp.x = clamp(bp.x, 0, math.max(0, vw - pw))
    bp.y = clamp(bp.y, 0, math.max(0, vh - ph))
    local hovered = inBounds(bp.x, bp.y, pw, ph)
    if Input.down then
        if not State.BubbleDrag and hovered and Input.clicked then
            State.BubbleDrag = true; State.BubbleMoved = false
            State.BubbleOff = Vector2.new(Input.mx - bp.x, Input.my - bp.y)
        end
        if State.BubbleDrag then
            local nx, ny = math.floor(Input.mx - State.BubbleOff.X), math.floor(Input.my - State.BubbleOff.Y)
            if math.abs(nx - bp.x) > 2 or math.abs(ny - bp.y) > 2 then State.BubbleMoved = true end
            bp.x = clamp(nx, 0, math.max(0, vw - pw))
            bp.y = clamp(ny, 0, math.max(0, vh - ph))
        end
    else
        if State.BubbleDrag and not State.BubbleMoved then UI:Minimize() end
        State.BubbleDrag = false
    end
    State.BubbleHover = State.BubbleHover or newSpring(0, 16)
    State.BubbleHover.goal = (hovered or State.BubbleDrag) and 1 or 0
    local hv = springStep(State.BubbleHover, dt)
    local x, y = bp.x, bp.y
    if ShadowOn then
        local SH = { 0.12, 0.08, 0.05, 0.025 }
        for i = 1, #SH do
            local s = i * 3
            rect("bub.sh" .. i, x - s, y - s + 4, pw + s * 2, ph + s * 2, Color3.new(0, 0, 0), SH[i], 119, 12 + s)
        end
    end
    rect("bub.bg", x, y, pw, ph, Theme.WindowBg, OP.Window, 120, 12)
    if hv > 0.01 then rect("bub.hl", x, y, pw, ph, Theme.TabHighlight, 0.10 * hv, 121, 12) end
    outline("bub.bd", x, y, pw, ph, lerpColor(Theme.WindowBorder, Theme.Accent, hv), lerp(OP.Border, 0.75, hv), 122, 12)
    local tx, ty, ts = x + 7, y + 7, 26
    rect("bub.logo", tx, ty, ts, ts, Theme.Accent, 1, 123, 7)
    text("bub.lt", (title:match("[%w]") or "?"):upper(), tx + ts / 2, ty + ts / 2, 13, Color3.fromRGB(15, 15, 15), 124, true)
    text("bub.tx", title, x + 42, y + 6, 13, Theme.Title, 123)
    text("bub.hn", hint, x + 42, y + 23, 11, Theme.SubText, 123)
    local ic = TitleIcons.max
    if ic then image("bub.ic", ic, x + pw - 26, y + 13, 14, 14, lerp(0.45, 1, hv), 123) end
end

local function step()
    if not isrbxactive() then pointer.queue={} pointer.held=false Input.down=false return end
    State.InStep = true
    local now = tick()
    local dt = State.LastTime and (now - State.LastTime) or 0.016
    if dt > 0.1 then dt = 0.1 elseif dt < 0 then dt = 0.016 end
    State.LastTime = now

    if State.FadingOut then
        local p = (now - (State.FadeStart or now)) / 0.45
        RenderFade = clamp(1 - p, 0, 1)
        if p >= 1 then
            State.FadingOut = false
            RenderFade = 1
            State.InStep = false
            UI:Stop()
            for _, fn in ipairs(UI._postUnload or {}) do safe(fn) end
            return
        end
    end

    pollInput()
    local clicks = {}
    local function ck(vk) local c = clicks[vk]; if c == nil then c = keyEdge(vk); clicks[vk] = c; if c then State.Dirty = true end end return c end

    local busy = State.KBListening ~= nil or State.Focused ~= nil
    pollKeybinds(ck)
    pollTextInput(ck)
    local wantBlock = State.Focused ~= nil or State.KBListening ~= nil
    if wantBlock ~= (State.InputBlocked or false) then
        State.InputBlocked = wantBlock
        if setrobloxinput then pcall(setrobloxinput, not wantBlock) end
    end
    if not busy and ck(State.MenuKey) then UI:Minimize() end

    local needDraw = State.Dirty or AnimActive or Input.clicked or Input.rclicked or Input.down ~= State.lastDown
        or Input.mx ~= State.lastMx or Input.my ~= State.lastMy
        or State.Focused or State.Dialog or State.Overlay or #Notifs > 0 or State.FadingOut or State.WinAnim
        or State.Drag or State.Resizing or (now - (State.lastDraw or 0)) > 0.25
    if not needDraw then State.InStep = false; return end
    State.Dirty, AnimActive = false, false
    State.lastMx, State.lastMy, State.lastDown, State.lastDraw = Input.mx, Input.my, Input.down, now
    CurTick = CurTick + 1

    if #Notifs > 0 or State.Dialog then State.Vw, State.Vh = getViewport() end
    State.MinFade = State.MinFade or newSpring(State.Minimized and 0 or 1, 18)
    State.MinFade.goal = State.Minimized and 0 or 1
    local mf = springStep(State.MinFade, dt)
    if math.abs(mf - State.MinFade.goal) < 0.02 then mf = State.MinFade.goal; State.MinFade.v = mf end
    local baseFade = RenderFade
    local saveC, saveD = Input.clicked, Input.down
    if mf > 0 then
        if State.Minimized then Input.clicked = false; Input.down = false end
        RenderFade = baseFade * mf
        renderWindow(dt)
        Input.clicked, Input.down = saveC, saveD
    end

    RenderFade = baseFade
    renderDialog(dt)
    renderNotifs(dt)
    cleanup()
    State.InStep = false
end

function UI:_RemoveAll()
    for _, c in pairs(Cache) do
        if c.Obj and c.Obj.Remove then pcall(function() c.Obj:Remove() end) end
    end
    Cache = {}; Visible = {}; GCache = {}
end

UI.Version = "1.0.0"
UI.Unloaded = false
UI.Loaded = false

function UI:Start()
    local prev = _G.__Fluent
    if prev and prev ~= UI and prev._RemoveAll then pcall(function() prev:_RemoveAll() end) end
    _G.__Fluent = UI
    if State.Running then _G.__FluentToken = State.Token; return end
    local token = {}
    _G.__FluentToken = token; State.Token = token; State.Running = true
    UI.Loaded = true; UI.Unloaded = false
    task.spawn(function()
        while _G.__FluentToken == token do
            local t0 = os.clock()
            Stats.calls, Stats.writes = 0, 0
            local ok, err = pcall(step)
            local ms = (os.clock() - t0) * 1000
            Stats.frames = Stats.frames + 1
            Stats.ms = Stats.ms * 0.95 + ms * 0.05
            if ms > Stats.worst then Stats.worst = ms end
            Stats.last = { calls = Stats.calls, writes = Stats.writes, ms = ms }
            if not ok then H.Stats.menuError=tostring(err) else H.Stats.menuError=nil end
            State.InStep = false
            Input.prevDown = Input.down
            if not isrbxactive() then
                task.wait(0.1)
            else
                local frame = 1 / (UI.FPS or 120)
                local used = os.clock() - t0
                task.wait(used < frame and (frame - used) or 0)
            end
        end
        State.Running = false
        UI.Loaded = false
        if State.InputBlocked and setrobloxinput then pcall(setrobloxinput, true) end
        State.InputBlocked = false
        pcall(function() UI:_RemoveAll() end)
    end)
end

local function releaseInput()
    if State.InputBlocked and setrobloxinput then pcall(setrobloxinput, true) end
    State.InputBlocked = false
end
function UI:Stop()
    releaseInput()
    if _G.__FluentToken == State.Token then _G.__FluentToken = nil end
    State.Running = false
    UI:_RemoveAll()
end

function UI:Destroy()
    if State.FadingOut then return end
    UI.Unloaded = true
    UI.Loaded = false
    for _, fn in ipairs(UI._onUnload or {}) do safe(fn) end
    if State.Running then
        State.FadingOut = true
        State.FadeStart = tick()
    else
        UI:Stop()
        for _, fn in ipairs(UI._postUnload or {}) do safe(fn) end
    end
end

local NotifyColors = {
    Info = Color3.fromRGB(96, 175, 230), Success = Color3.fromRGB(108, 203, 95),
    Warning = Color3.fromRGB(240, 190, 60), Error = Color3.fromRGB(240, 120, 130),
}
function UI:Notify(cfg)
    cfg = cfg or {}
    NotifId = NotifId + 1
    local lines = wrapText(cfg.Content or "", 13, 282)
    local subLines = cfg.SubContent and wrapText(cfg.SubContent, 13, 282) or nil
    local n = {
        id = NotifId, title = cfg.Title or "Notification", lines = lines, subLines = subLines,
        buttons = cfg.Buttons, duration = cfg.Duration, born = tick(),
        color = cfg.Color or NotifyColors[cfg.Type or ""],
        slide = newSpring(1, 13), alpha = newSpring(0, 13), dying = false,
    }
    n.slide.goal = 0; n.alpha.goal = 1
    table.insert(Notifs, n)
    return n
end

function UI:Minimize()
    State.Minimized = not State.Minimized
    State.Overlay = nil; State.KBListening = nil; State.Focused = nil
    if State.Minimized then
        if not State.BubblePlaced then
            State.BubblePlaced = true
            State.BubblePos.x = State.Win.x
            State.BubblePos.y = State.Win.y
        end
        State.Drag = false; State.Glide = nil
        if not State.MinNotified then
            State.MinNotified = true
            UI:Notify({ Title = UI.Title or "Menu", Content = "Press " .. (State.MenuKeyName or "End") .. " to open the menu again.", Duration = 6 })
        end
    end
    for _, fn in ipairs(UI._onMinimized or {}) do safe(fn, State.Minimized) end
end

function UI:Maximize(on)
    local win = State.Win
    if on == nil then on = not State.Maximized end
    if on and not State.Maximized then
        State.PreMax = { x = win.x, y = win.y, w = win.w, h = win.h }
        local vw, vh = getViewport()
        State.WinTarget = { x = 0, y = 0, w = vw, h = vh }
        State.WinAnim = true
        State.Maximized = true
        State.Drag = false; State.Glide = nil
    elseif not on and State.Maximized then
        local p = State.PreMax
        if p then State.WinTarget = { x = p.x, y = p.y, w = p.w, h = p.h }; State.WinAnim = true end
        State.Maximized = false
    end
    for _, fn in ipairs(UI._onMaximized or {}) do safe(fn, State.Maximized) end
end

function UI:SafeCallback(fn, ...)
    return safe(fn, ...)
end

UI.Options = Options
UI.Ignore = {}
UI._onUnload = {}
UI._postUnload = {}
UI._onThemeChanged = {}
function UI:OnFontChanged(fn) if type(fn) == "function" then UI._onFontChanged = UI._onFontChanged or {}; table.insert(UI._onFontChanged, fn) end return UI end
function UI:OnThemeChanged(fn) if type(fn) == "function" then table.insert(UI._onThemeChanged, fn) end return UI end
UI._onMinimized = {}
UI._onMaximized = {}
function UI:OnMinimized(fn) if type(fn) == "function" then table.insert(UI._onMinimized, fn) end return UI end
function UI:OnMaximized(fn) if type(fn) == "function" then table.insert(UI._onMaximized, fn) end return UI end
function UI:OnUnload(fn) if type(fn) == "function" then table.insert(UI._onUnload, fn) end return UI end
function UI:OnPostUnload(fn) if type(fn) == "function" then table.insert(UI._postUnload, fn) end return UI end
function UI:SetIgnoreIndexes(list)
    UI.Ignore = {}
    if type(list) == "table" then for _, id in ipairs(list) do UI.Ignore[id] = true end end
    return UI
end

local function serializeEl(el)
    local k = el.kind
    if k == "toggle" then return { t = "b", v = el.value }
    elseif k == "slider" then return { t = "n", v = el.value }
    elseif k == "input" then return { t = "s", v = el.text }
    elseif k == "dropdown" then
        if el.multi then
            local arr = {}
            for opt, on in pairs(el.value) do if on then arr[#arr + 1] = opt end end
            return { t = "dm", v = arr }
        end
        return { t = "d", v = el.value }
    elseif k == "colorpicker" then local c = el.value; return { t = "c", r = c.R, g = c.G, b = c.B, a = el.hasAlpha and el.alpha or nil }
    elseif k == "keybind" then return { t = "k", key = el.key, name = el.keyName, mode = el.mode } end
end

local function deserializeEl(el, d)
    if not d then return end
    local k = el.kind
    if k == "toggle" then el:SetValue(d.v and true or false)
    elseif k == "slider" then if d.v then el:SetValue(d.v) end
    elseif k == "input" then el:SetValue(tostring(d.v or ""))
    elseif k == "dropdown" then
        if el.multi then
            local m = {}
            if type(d.v) == "table" then for _, o in ipairs(d.v) do m[o] = true end end
            el:SetValue(m)
        elseif d.v then el:SetValue(d.v) end
    elseif k == "colorpicker" then
        if d.a ~= nil then el:SetValueRGB(Color3.new(d.r or 0, d.g or 0, d.b or 0), 1 - d.a)
        else el:SetValue(Color3.new(d.r or 0, d.g or 0, d.b or 0)) end
    elseif k == "keybind" then
        el.key = d.key; el.keyName = d.name or "None"
        if d.mode then el.mode = normMode(d.mode) end
        safe(el.changed, el.keyName)
    end
end

local function cfgDir() return State.Folder or "Fluent" end
function UI:SetFolder(name)
    name = tostring(name or "Fluent")
    State.Folder = name
    local acc
    for seg in name:gmatch("[^/\\]+") do
        acc = acc and (acc .. "/" .. seg) or seg
        pcall(function() makefolder(acc) end)
    end
    return UI
end

function UI:SaveConfig(name)
    name = name or UI.ConfigName or "default"
    local data = {}
    for id, el in pairs(Options) do
        if not UI.Ignore[id] then
            local s = serializeEl(el)
            if s then data[id] = s end
        end
    end
    pcall(function() makefolder(cfgDir()) end)
    local ok, json = pcall(function() return game:GetService("HttpService"):JSONEncode(data) end)
    if ok and json then pcall(function() writefile(cfgDir() .. "/" .. name .. ".json", json) end) end
    return ok == true
end

function UI:LoadConfig(name)
    name = name or UI.ConfigName or "default"
    local ok, content = pcall(function() return readfile(cfgDir() .. "/" .. name .. ".json") end)
    if not ok or not content then return false end
    local dok, data = pcall(function() return game:GetService("HttpService"):JSONDecode(content) end)
    if not dok or type(data) ~= "table" then return false end
    for id, d in pairs(data) do
        local el = Options[id]
        if el then pcall(deserializeEl, el, d) end
    end
    if UI.ThemeName then pcall(function() UI:SetTheme(UI.ThemeName) end) end
    return true
end

function UI:SetTheme(name)
    local p = Palettes[name]
    if not p then return end
    for k, v in pairs(Palettes.Dark) do Theme[k] = v end
    for k, v in pairs(p) do Theme[k] = v end
    UI.ThemeName = name
    for _, fn in ipairs(UI._onThemeChanged) do safe(fn, name) end
end

function UI:SetFont(name)
    if name == nil or name == "Matcha" then FontName = nil
    elseif GlyphFonts[name] then FontName = name
    else return end
    GCache = {}
    for _, t in ipairs(Tabs) do
        for _, g in ipairs(t.groups) do
            for _, el in ipairs(g.elements) do el._wrapW = nil end
        end
    end
    for _, fn in ipairs(UI._onFontChanged or {}) do safe(fn, name) end
end
function UI:GetFont() return FontName or "Matcha" end
function UI:Refresh() State.Dirty = true; return UI end
function UI:GetStats()
    local n = 0
    for _ in pairs(Cache) do n = n + 1 end
    local s = { avgMs = Stats.ms, worstMs = Stats.worst, frames = Stats.frames, objects = n,
        calls = Stats.last.calls, writes = Stats.last.writes, lastMs = Stats.last.ms }
    Stats.worst = 0
    return s
end
function UI:SetErrorHandler(fn) UI._errorHandler = type(fn) == "function" and fn or nil; return UI end
function UI:SetShineSweep(on, color) UI.ShineSweep = on and true or false; UI.ShineColor = color or UI.ShineColor; return UI end
function UI:RegisterCustomTheme(name, colors)
    if type(name) ~= "string" or type(colors) ~= "table" then return end
    if not Palettes[name] then table.insert(UI.Themes, name) end
    Palettes[name] = colors
end
function UI:SetTags(tags) UI.Tags = tags; return UI end
function UI:SetShadow(on) ShadowOn = on ~= false end
function UI:SetCompact(on) Compact = on and true or false; return UI end
local TextSizes = { Small = 0, Normal = 1, Large = 2 }
function UI:SetTextSize(v)
    if type(v) == "string" then v = TextSizes[v] end
    if type(v) == "number" then TextBump = math.clamp(math.floor(v), 0, 3) end
    for _, t in ipairs(Tabs) do for _, g in ipairs(t.groups) do for _, el in ipairs(g.elements) do el._wrapW = nil end end end
    return UI
end
function UI:GetTextSize() for k, v in pairs(TextSizes) do if v == TextBump then return k end end return "Normal" end
function UI:GetCompact() return Compact end

function UI:SetTranslucent(on)
    OP.Window = (on == false) and 1 or 0.99
end

function UI:GetConfigs()
    local out = {}
    pcall(function()
        for _, path in ipairs(listfiles(cfgDir())) do
            local name = tostring(path):match("([^/\\]+)%.json$")
            if name and name ~= "interface" then out[#out + 1] = name end
        end
    end)
    table.sort(out)
    return out
end

function UI:SetAutoload(name)
    pcall(function() makefolder(cfgDir()) end)
    pcall(function() writefile(cfgDir() .. "/autoload.txt", tostring(name)) end)
end

function UI:GetAutoload()
    local ok, content = pcall(function() return readfile(cfgDir() .. "/autoload.txt") end)
    if ok and content and content ~= "" then return content end
    return nil
end

function UI:LoadAutoloadConfig()
    local name = UI:GetAutoload()
    if name then return UI:LoadConfig(name) end
    return false
end

function UI:SaveInterfaceSettings()
    local data = { Theme = UI.ThemeName, Translucent = OP.Window < 1, MenuKey = State.MenuKey, MenuKeyName = State.MenuKeyName,
        Font = FontName or "Matcha", Shadow = ShadowOn, ShineSweep = UI.ShineSweep, Compact = Compact, TextSize = UI:GetTextSize() }
    pcall(function() makefolder(cfgDir()) end)
    local ok, json = pcall(function() return game:GetService("HttpService"):JSONEncode(data) end)
    if ok and json then pcall(function() writefile(cfgDir() .. "/interface.json", json) end) end
end

function UI:LoadInterfaceSettings()
    local ok, content = pcall(function() return readfile(cfgDir() .. "/interface.json") end)
    if not ok or not content then return nil end
    local dok, data = pcall(function() return game:GetService("HttpService"):JSONDecode(content) end)
    if dok and type(data) == "table" then return data end
    return nil
end

function UI:CreateWindow(cfg)
    cfg = cfg or {}
    State.Win.w = (cfg.Size and cfg.Size.X) or 580
    State.Win.h = (cfg.Size and cfg.Size.Y) or 460
    if cfg.MinSize then State.MinW = cfg.MinSize.X or State.MinW; State.MinH = cfg.MinSize.Y or State.MinH end
    if cfg.TabWidth then RAIL_W = math.max(80, math.floor(cfg.TabWidth)) end
    if cfg.Resize then
        local vw, vh = getViewport()
        local scale = math.min(1, vw / 1920, vh / 1080)
        State.Win.w = math.max(State.MinW, math.floor(State.Win.w * scale))
        State.Win.h = math.max(State.MinH, math.floor(State.Win.h * scale))
    end
    UI.Title = cfg.Title or "Fluent"
    UI.SubTitle = cfg.SubTitle or ""
    UI.ConfigName = cfg.ConfigName
    if cfg.Translucent ~= nil then UI:SetTranslucent(cfg.Translucent) end
    if cfg.Font ~= nil then UI:SetFont(cfg.Font) end
    UI.Tags = cfg.Tags
    UI.ShineSweep = cfg.Shine ~= false
    if type(cfg.ShineColor) == "userdata" or typeof(cfg.ShineColor) == "Color3" then UI.ShineColor = cfg.ShineColor end
    UI.UserInfo = cfg.UserInfo or cfg.UserInfoTop or false
    UI.UserInfoTop = cfg.UserInfoTop or false
    UI.UserInfoTitle, UI.UserInfoSubtitle, UI.UserInfoColor = cfg.UserInfoTitle, cfg.UserInfoSubtitle, cfg.UserInfoColor
    if cfg.Search then
        UI.SearchEl = mkInput({ Title = "", Placeholder = "Search..." })
        UI.SearchEl.fullWidth = true; UI.SearchEl.bare = true
    end
    if cfg.Shadow ~= nil then ShadowOn = cfg.Shadow and true or false end
    if cfg.Compact ~= nil then Compact = cfg.Compact and true or false end
    if type(cfg.FPS) == "number" then UI.FPS = math.clamp(cfg.FPS, 30, 360) end
    if cfg.TextSize ~= nil then UI:SetTextSize(cfg.TextSize) end
    UI:SetTheme((cfg.Theme and Palettes[cfg.Theme]) and cfg.Theme or "Dark")
    if cfg.MinimizeKey ~= nil then
        local vk, name = resolveKey(cfg.MinimizeKey)
        if vk then State.MenuKey = vk; State.MenuKeyName = name end
    end
    center()
    preloadMaps()

    local Window = {}
    function Window:AddTab(arg)
        local name, icon
        if type(arg) == "table" then name = arg.Title or arg.Name or "Tab"; icon = arg.Icon else name = arg or "Tab" end
        local loose = { title = nil, elements = {} }
        local tab = { name = name, groups = { loose }, current = loose, icon = icon }
        table.insert(Tabs, tab)
        if icon then loadIcon(icon, function(data) tab.iconData = data end) end
        local function addTo(group, c, e)
            e.id = c.Id or c.Flag
            e.icon = c.Icon
            e._group = group
            if e.kind == "toggle" and c.Keybind then
                local kb = c.Keybind
                local kdef, kmode
                if type(kb) == "table" then kdef = kb.Default or kb.Key or kb[1]; kmode = kb.Mode else kdef = kb end
                kmode = kmode or c.KeybindMode or "Toggle"
                e.keybind = mkKeybind({ Default = kdef, Mode = kmode, Callback = function() if normMode(kmode) == "Toggle" then e:SetValue(not e.value) end end })
            end
            table.insert(group.elements, e)
            if e.id then Options[e.id] = e end
            if e.icon then loadIcon(e.icon, function(data) e.iconData = data end) end
            return e
        end
        local function norm(a, b)
            if type(a) == "string" and type(b) == "table" then b.Id = b.Id or a; return b end
            if type(a) == "table" then return a end
            return {}
        end
        local bindAdders
        bindAdders = function(I, getGroup)
            local function A(mk) return function(_, a, b) local c = norm(a, b); return addTo(getGroup(), c, mk(c)) end end
            I.AddParagraph = A(mkParagraph)
            I.AddButton = A(mkButton)
            I.AddToggle = A(mkToggle)
            I.AddSlider = A(mkSlider)
            I.AddDropdown = A(mkDropdown)
            I.AddKeybind = A(mkKeybind)
            I.AddColorpicker = A(mkColorpicker)
            I.AddInput = A(mkInput)
            I.AddDivider = A(mkDivider)
            I.AddSpace = A(mkSpace)
            I.AddCode = A(mkCode)
            I.AddImage = A(mkImage)
            I.AddButtonRow = A(mkButtonRow)
            function I:AddGroup(a)
                local c = norm(a)
                local el = { kind = "columns", cols = {}, gap = c.Gap or 8, hover = newSpring(0, 14) }
                addTo(getGroup(), c, el)
                local G = {}
                function G:AddElement()
                    local col = { elements = {} }
                    table.insert(el.cols, col)
                    return bindAdders({}, function() return col end)
                end
                G.AddColumn = G.AddElement
                return G
            end
            return I
        end
        local TI = bindAdders({}, function() return tab.current end)
        local function newSection(title, icon, collapsible, open)
            local g = { title = title or "Section", elements = {}, collapsible = collapsible, open = open ~= false }
            if icon then loadIcon(icon, function(data) g.iconData = data end) end
            table.insert(tab.groups, g)
            tab.current = g
            local S = bindAdders({}, function() return g end)
            function S:SetOpen(v) g.open = v and true or false; return S end
            function S:SetTitle(t) g.title = tostring(t); return S end
            return S
        end
        function TI:AddSection(title, icon) return newSection(title, icon, false, true) end
        function TI:AddCollapsibleSection(title, icon, open) return newSection(title, icon, true, open) end
        return TI
    end
    function Window:SelectTab(i) State.ActiveTab = i end
    function Window:Show() if State.Minimized then UI:Minimize() end end
    function Window:Hide() if not State.Minimized then UI:Minimize() end end
    function Window:Dialog(dcfg)
        dcfg = dcfg or {}
        local lines = {}
        for ln in (tostring(dcfg.Content or "") .. "\n"):gmatch("(.-)\n") do table.insert(lines, ln) end
        if #lines > 0 and lines[#lines] == "" then table.remove(lines) end
        local d = { title = dcfg.Title or "Dialog", content = tostring(dcfg.Content or ""), lines = lines, buttons = dcfg.Buttons or { { Title = "OK" } }, onClosing = {}, onClosed = {} }
        if dcfg.Input then
            local ic = type(dcfg.Input) == "table" and dcfg.Input or {}
            d.input = mkInput({ Title = "", Placeholder = ic.Placeholder or "", Default = ic.Default, Numeric = ic.Numeric })
            d.input.fullWidth = true; d.input.bare = true
        end
        State.Dialog = d
        local handle = {}
        function handle:Close() d.closing = true end
        function handle:OnClosing(fn) if type(fn) == "function" then table.insert(d.onClosing, fn) end return handle end
        function handle:OnClosed(fn) if type(fn) == "function" then table.insert(d.onClosed, fn) end return handle end
        if dcfg.Yield and not State.InStep then
            while State.Dialog do task.wait() end
        end
        return handle
    end
    function Window:BuildConfigSection(tab)
        local section = tab:AddSection("Configuration")
        local function setHeader() section:SetTitle("Configuration  -  autoload: " .. (UI:GetAutoload() or "none")) end
        local function say(msg, kind) UI:Notify({ Title = "Config", Content = msg, Type = kind, Duration = 3 }) end
        local row = section:AddGroup({ Gap = 8 })
        local c1, c2 = row:AddElement(), row:AddElement()
        local nameInput = c1:AddInput({ Title = "", Placeholder = "Config name..." })
        nameInput.fullWidth = true
        local list = c2:AddDropdown({ Title = "Config", Options = UI:GetConfigs(), AllowNull = true })
        local function picked()
            local name = list.value
            if not name or name == "" or name == "None" then say("No config selected", "Warning"); return nil end
            return name
        end
        section:AddButtonRow({ Buttons = {
            { Title = "Create", Accent = true, Callback = function()
                local name = nameInput.text
                if not name or name:gsub("%s", "") == "" then return say("Type a config name first", "Warning") end
                UI:SaveConfig(name)
                list:SetValues(UI:GetConfigs())
                list:SetValue(name)
                say("Created '" .. name .. "'", "Success")
            end },
            { Title = "Load", Callback = function()
                local name = picked()
                if not name then return end
                if UI:LoadConfig(name) then say("Loaded '" .. name .. "'", "Success") else say("Failed to load '" .. name .. "'", "Error") end
            end },
            { Title = "Save", Callback = function()
                local name = picked()
                if not name then return end
                UI:SaveConfig(name)
                say("Saved '" .. name .. "'", "Success")
            end },
            { Title = "Refresh", Callback = function()
                list:SetValues(UI:GetConfigs())
                say("Found " .. #UI:GetConfigs() .. " config(s)", "Info")
            end },
            { Title = "Autoload", Callback = function()
                local name = picked()
                if not name then return end
                UI:SetAutoload(name)
                setHeader()
                say("'" .. name .. "' will autoload", "Success")
            end },
        } })
        setHeader()
        return section
    end
    function Window:BuildInterfaceSection(tab)
        local s = UI:LoadInterfaceSettings() or {}
        if s.Theme then UI:SetTheme(s.Theme) end
        if s.Translucent ~= nil then UI:SetTranslucent(s.Translucent) end
        if s.MenuKey then State.MenuKey = s.MenuKey; State.MenuKeyName = s.MenuKeyName or KeyName[s.MenuKey] or "?" end
        if s.Font then UI:SetFont(s.Font) end
        if s.Shadow ~= nil then ShadowOn = s.Shadow and true or false end
        if s.ShineSweep ~= nil then UI.ShineSweep = s.ShineSweep and true or false end
        if s.Compact ~= nil then Compact = s.Compact and true or false end
        if s.TextSize ~= nil then UI:SetTextSize(s.TextSize) end
        local section = tab:AddSection("Interface")
        section:AddDropdown({ Title = "Theme", Description = "Changes the interface theme", Options = UI.Themes, Default = UI.ThemeName or "Dark", Callback = function(v)
            UI:SetTheme(v); UI:SaveInterfaceSettings()
        end })
        section:AddDropdown({ Title = "Font", Description = "Font for the big texts (title, tab header)", Options = UI.Fonts, Default = FontName or "Matcha", Callback = function(v)
            UI:SetFont(v); UI:SaveInterfaceSettings()
        end })
        section:AddToggle({ Title = "Shadow", Description = "Soft shadow behind the window", Default = ShadowOn, Callback = function(v)
            ShadowOn = v; UI:SaveInterfaceSettings()
        end })
        section:AddDropdown({ Title = "Text size", Options = { "Small", "Normal", "Large" }, Default = UI:GetTextSize(), Callback = function(v)
            UI:SetTextSize(v); UI:SaveInterfaceSettings()
        end })
        section:AddToggle({ Title = "Compact", Description = "Smaller elements, more on screen", Default = Compact, Callback = function(v)
            Compact = v; UI:SaveInterfaceSettings()
        end })
        section:AddToggle({ Title = "Shine effect", Description = "A soft light sweeps across the window", Default = UI.ShineSweep, Callback = function(v)
            UI.ShineSweep = v; UI:SaveInterfaceSettings()
        end })
        section:AddToggle({ Title = "Translucent", Description = "Subtle translucency vs solid", Default = OP.Window < 1, Callback = function(v)
            UI:SetTranslucent(v); UI:SaveInterfaceSettings()
        end })
        local kb = section:AddKeybind({ Title = "Minimize bind", Default = State.MenuKeyName })
        kb:OnChanged(function()
            State.MenuKey = kb.key or State.MenuKey
            State.MenuKeyName = kb.keyName or State.MenuKeyName
            UI:SaveInterfaceSettings()
        end)
        return section
    end

    if cfg.AutoStep ~= false then UI:Start() end
    return Window
end

return Fluent

end
local function setupMenu()
 local ui=createLibrary()
 Coach.ui=ui
 local win=ui:CreateWindow({Title="Pool Advisor",SubTitle="2.3   Drag to move",Size=Vector2.new(620,500),
  Theme="Midnight",Shine=false,Shadow=false,Font="Matcha",MinimizeKey="End",UserInfo=false,Search=false,AutoStep=false})
 local play=win:AddTab({Title="Shot advisor"})
 local team=win:AddTab({Title="Match"})
 local look=win:AddTab({Title="Display"})
 local shot=play:AddSection("Next shot")
 local report=shot:AddParagraph({Title="Recommendation",Content="Waiting for table"})
 local sync={}
 local function toggle(sec,id,title,obj,key)
  local t=sec:AddToggle(id,{Title=title,Default=obj[key],Callback=function(v)
   obj[key]=v
   if key=="banks" then Coach.epoch=Coach.epoch+1 end
  end})
  sync[#sync+1]=function() if t.value~=obj[key] then t:SetValue(obj[key]) end end
 end
 toggle(shot,"advisor","Recommend a shot   /   F7",Coach,"enabled")
 toggle(shot,"banks","Try one rail if no direct pot works",Coach,"banks")
 toggle(shot,"preview","Show preview   /   X",H,"Enabled")
 toggle(shot,"extras","Extra collision paths   /   Space",H,"ShowCollisions")
 shot:AddParagraph({Title="Reading the table",Content="Aim at the cyan circle. Follow green to POT. Red warns of a foul. Use center spin for recommendations."})
 local match=team:AddSection("Team and turn")
 local status=match:AddParagraph({Title="Current match",Content="Reading table"})
 match:AddDropdown("format",{Title="Team size",Values={"Auto","1v1","2v2","3v3"},Default=1,Callback=function(v) Coach.mode=v end})
 local group=match:AddDropdown("group",{Title="Your team's balls   /   H",Values={"Auto","Solid","Stripe"},Default=1,
  Callback=function(v) H.Group=v=="Auto" and "Unknown" or v end})
 match:AddDropdown("turn",{Title="Turn override",Values={"Auto","Play","Wait"},Default=1,Callback=function(v) Coach.manualTurn=v end})
 match:AddButton({Title="Reset ball assignment",Callback=Coach.reset})
 match:AddParagraph({Title="Auto detection",Content="Uses explicit HUD text. If the scoreboard only shows icons, select your team’s balls. Team size labels the match. Use Wait to hide advice between turns."})
 local style=look:AddSection("Appearance")
 style:AddDropdown("theme",{Title="Theme",Values={"Midnight","Dark","Darker","Amethyst","Emerald","Light"},Default=1,Callback=function(v) ui:SetTheme(v) end})
 style:AddSlider("width",{Title="Recommendation line width",Min=1,Max=5,Rounding=0,Default=2,Callback=function(v) Coach.width=v end})
 style:AddToggle("glass",{Title="Translucent window",Default=true,Callback=function(v) ui:SetTranslucent(v) end})
 ui:SetTranslucent(true)
 style:AddParagraph({Title="Shortcuts",Content="F8 switches cursor coordinates. F9 clicks at the pointer. End toggles the menu. Hold O to unload. Closing the window also unloads the advisor."})
 style:AddButton({Title="Unload Pool Advisor",Callback=function() H.Stop() end})
 ui:OnUnload(function() if H.Running then H.Stop() end end)
 ui:Start()
 task.spawn(function()
  local last,prev
  while H.Running and not ui.Unloaded do
   local msg=Coach.summary or "Waiting for table"
   local format=Coach.mode=="Auto" and (Coach.detected or "Size unknown") or Coach.mode
   local turn=Coach.manualTurn=="Auto" and (Coach.turn or "Turn unknown") or Coach.manualTurn
   local info=format.."   /   "..ownGroup.."   /   "..turn
   if last~=msg then report:SetContent(msg) last=msg end
   if prev~=info then status:SetContent(info) prev=info end
   local side=H.Group=="Unknown" and "Auto" or H.Group
   if group.value~=side then group:SetValue(side) end
   for _,fn in ipairs(sync) do fn() end
   task.wait(0.05)
  end
 end)
end
local menuOK,menuErr=pcall(setupMenu)
if not menuOK then
 H.Stats.menuError=tostring(menuErr)
 print("Pool Advisor menu unavailable: "..tostring(menuErr))
end
