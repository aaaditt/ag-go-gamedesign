--!strict
-- How a winner holds their arms: poses that come with some prize paints (Rivals). Hands are
-- measured from the middle of the body: right, up, forward. AvatarActs strikes them in the
-- seat over the line, Podium on the block.

export type Pose = { left: Vector3, right: Vector3, sway: number, beat: number, lean: number, nod: number }

local POSES: { [string]: Pose } = {
	salute = { left = Vector3.new(-1.1, -0.4, 0.2), right = Vector3.new(0.6, 2, 0.6), sway = 0, beat = 1, lean = -0.12, nod = 0.1 },
	banjo = { left = Vector3.new(-1.5, 1.1, 0.9), right = Vector3.new(0.4, 0.3, 0.9), sway = 0.4, beat = 18, lean = -0.15, nod = -0.1 },
	star = { left = Vector3.new(-1, 0.1, 0.3), right = Vector3.new(1.1, 3, 0.4), sway = 0.12, beat = 5, lean = -0.1, nod = 0.3 },
	flex = { left = Vector3.new(-1.3, 1.9, 0.2), right = Vector3.new(1.3, 1.9, 0.2), sway = 0.2, beat = 7, lean = -0.18, nod = 0.1 },
}

return POSES
