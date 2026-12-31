-- The tutorial's training camp, as drawn in docs/tutorial-map.html: x runs along the road, z from the road to the forest.
local origin=require(script.Parent.Config).DrillOrigin -- the camp's middle, on the ground
local Camp={
	W=800,D=600,
	-- Half the ground's side. Surfaces.luau (rangeHeight) has the same 1000: change both.
	GROUND=1000,
	-- Middle and clear width. No beam on top: the Shellrazer's ramp swings down through it.
	gate={430,64},
	-- Middle, radius and which way the gap in the logs faces. Trevor's is first.
	pits={{195,125,54,0},{70,72,34,.4},{74,178,34,-.4},{172,244,34,-1.4}},
	spawn={252,440},
	lane={540,440},
	range={665,447},
	target={665,483},
	yard={690,385},
	track={575,222}, -- the sprint lane's start
	finish={575,425},
	dummies={},
}
for i=0,17 do Camp.dummies[i+1]={630+i%6*24,300+i//6*32} end

-- The world position of a point of the drawing, y studs over the ground.
function Camp.at(p,y)
	return origin+Vector3.new(p[1]-Camp.W/2,y or 0,Camp.D/2-p[2])
end
-- Whether world position v is within r studs of a point of the drawing, on the flat.
function Camp.near(v,p,r)
	local at=Camp.at(p)
	return (v.X-at.X)^2+(v.Z-at.Z)^2<r*r
end
return Camp
