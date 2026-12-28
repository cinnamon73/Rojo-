-- Written by tools/classes/pack.py. See ClassPublisher.
local V = Vector3.new
return {
	Chunks = 12,
	Bytes = 1702390,
	Side = 512, -- of a texture, in pixels
	Bodies = {
		{
			Name = "Gunner", Hash = "27ccfabd3d32", Texture = 199731,
			Skin = { At = 0, Vertices = 7719, Triangles = 6272, Unit = 0.0000846562, Middle = V(0.0000, 2.7090, 0.0746) },
			Glows = {},
		},
		{
			Name = "Scout", Hash = "cfb929f86b14", Texture = 632866,
			Skin = { At = 462643, Vertices = 6347, Triangles = 6156, Unit = 0.0000848672, Middle = V(-0.0874, 2.7158, 0.0210) },
			Glows = {},
		},
		{
			Name = "Sheriff", Hash = "1ef4e9a69db4", Texture = 1043876,
			Skin = { At = 895778, Vertices = 5498, Triangles = 5440, Unit = 0.0000862079, Middle = V(0.0000, 2.7587, -0.0092) },
			Glows = {},
		},
		{
			Name = "Warlock", Hash = "85a819b41f9b", Texture = 1439478,
			Skin = { At = 1306788, Vertices = 4862, Triangles = 4746, Unit = 0.0000852117, Middle = V(0.0000, 2.7268, 0.0660) },
			Glows = {
				{ Limb = "UpperTorso", Color = Color3.fromRGB(176, 92, 255), Mesh = { At = 1437366, Vertices = 40, Triangles = 28, Unit = 0.0000015469, Middle = V(0.0000, 3.9240, -0.4478) } },
				{ Limb = "Head", Color = Color3.fromRGB(176, 92, 255), Mesh = { At = 1438374, Vertices = 48, Triangles = 16, Unit = 0.0000044438, Middle = V(0.0000, 4.9581, -0.3330) } },
			},
		},
	},
}
