#ifndef HITTABLE_H
#define HITTABLE_H

#include "Ray.h"

class Material;

class HitRecord
{
public:
	Point3 P;		// 교차점
	Vec3 Normal;	// 법선
	double T = 0.0; // ray parameter
	Material* MaterialPtr;
};

class Hittable
{
public:
	__device__ virtual bool Hit(
		const Ray& ray,
		double tMin,
		double tMax,
		HitRecord& hitRecord
	) const = 0;
};

#endif
