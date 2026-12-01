import bpy, math
from mathutils import Vector, Matrix, Quaternion
def rot_world(arm, bn, axis, deg):
    pb = arm.pose.bones[bn]; M = arm.data.bones[bn].matrix_local.to_3x3()
    R = Quaternion(Vector(axis), math.radians(deg)).to_matrix()
    pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = (M.inverted() @ R @ M).to_quaternion()
def move_world(arm, bn, v):
    pb = arm.pose.bones[bn]; M = arm.data.bones[bn].matrix_local.to_3x3()
    pb.location = M.inverted() @ Vector(v)
def reset(arm):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0); pb.scale = (1, 1, 1)
