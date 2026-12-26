#ifndef SPHERE_H
#define SPHERE_H

#include "Hittable.h"
#include <memory>

class Sphere : public Hittable
{
public:
	__device__ Sphere(const Point3& center, double radius, Material* material)
		: mCenter(center), mRadius(radius), mMaterial(material)
	{
	}

	__device__ bool Hit(
		const Ray& ray,
		double tMin,
		double tMax,
		HitRecord& hitRecord
	) const override
	{
		Vec3 oc = ray.Origin() - mCenter;
		double a = Dot(ray.Direction(), ray.Direction());
		double half_b = Dot(oc, ray.Direction());
		double c = Dot(oc, oc) - mRadius * mRadius;

		double discriminant = half_b * half_b - a * c;
		if (discriminant < 0.0) return false;

		double sqrtd = sqrt(discriminant);

		// 가까운 해 먼저
		double root = (-half_b - sqrtd) / a;
		if (root < tMin || root > tMax) {
			root = (-half_b + sqrtd) / a;
			if (root < tMin || root > tMax) return false;
		}

		hitRecord.T = root;
		hitRecord.P = ray.At(hitRecord.T);
		hitRecord.Normal = (hitRecord.P - mCenter) / mRadius;
		hitRecord.MaterialPtr = mMaterial;

		return true;
	}

private:
	Point3 mCenter;
	double mRadius = 0.0;
	Material* mMaterial;
};

#endif