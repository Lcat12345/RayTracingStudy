#ifndef CAMERA_H
#define CAMERA_H

#include "Ray.h"
#include "Vec3.h"

class Camera {
public:
	__device__ Camera()
	{
		lowerLeftCorner = Vec3(-2.0, -1.0, -1.0);
		horizontal = Vec3(4.0, 0.0, 0.0);
		vertical = Vec3(0.0, 2.0, 0.0);
		origin = Vec3(0.0, 0.0, 0.0);
	}

	__device__ Ray GetRay(double u, double v) const
	{
		Vec3 direction = lowerLeftCorner + u * horizontal + v * vertical - origin;
		return Ray(origin, direction);
	}

private:
	Vec3 origin;
	Vec3 lowerLeftCorner;
	Vec3 horizontal;
	Vec3 vertical;
};

#endif
