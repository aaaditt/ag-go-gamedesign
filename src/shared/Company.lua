--!strict
-- Who is near our own rig right now, rivals and real racers alike. HeatView writes it ten
-- times a second; the suspense, the slipstream and the messages only read it.

export type Near = {
	key: any, -- the same thing for the same racer
	name: string,
	nemesis: boolean, -- this course's own rival
	gap: number, -- studs further down the road than us; behind is below 0
	side: number, -- studs to our right
	level: boolean, -- on the same piece of road, not on one above or below
	root: BasePart,
}

return {
	racing = false,
	dist = 0, -- how far down we are
	total = 1,
	near = {} :: { Near },
}
