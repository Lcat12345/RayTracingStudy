#ifndef MATERIAL_H
#define MATERIAL_H

#include "Ray.h"
#include "Vec3.h"
#include <curand_kernel.h>

struct HitRecord;

__device__ Vec3 RandomInUnitSphere(curandState* localRandState)
{
	while (true)
	{
		Vec3 p(
			// [0,1] 난수 3개를 [-1,1]로 변환
			2.0 * curand_uniform(localRandState) - 1.0,
			2.0 * curand_uniform(localRandState) - 1.0,
			2.0 * curand_uniform(localRandState) - 1.0
		);

		if (p.LengthSquared() >= 1.0) continue;
		return p;
	}
}

class Material
{
public:
	__device__ virtual bool Scatter(
		const Ray& rayIn,
		const HitRecord& rec,
		Color& attenuation,
		Ray& scattered,
		curandState* localRandState
	) const = 0;
};

class Lambertian : public Material
{
public:
	__device__ Lambertian(const Color& albedo)
		: mAlbedo(albedo)
	{
	}

	__device__ bool Scatter(const Ray& rayIn, const HitRecord& hitRecord, Color& attenuation,
		Ray& scattered, curandState* localRandState) const override
	{
		Vec3 scatterDirection = hitRecord.Normal + RandomInUnitSphere(localRandState);

		// Catch degenerate scatter direction
		if (scatterDirection.NearZero())
		{
			scatterDirection = hitRecord.Normal;
		}

		scattered = Ray(hitRecord.P, scatterDirection);
		attenuation = mAlbedo;

		return true;
	}

private:
	Color mAlbedo;
};

class Metal : public Material
{
public:
	__device__ Metal(const Color& albedo, double fuzz)
		: mAlbedo(albedo)
		, mFuzz(fuzz < 1 ? fuzz : 1)
	{
	}

	__device__ bool Scatter(const Ray& rayIn, const HitRecord& hitRecord, Color& attenuation,
		Ray& scattered, curandState* localRandState) const override
	{
		Vec3 reflected = Reflect(rayIn.Direction(), hitRecord.Normal);
		reflected = UnitVector(reflected) + (mFuzz * RandomInUnitSphere(localRandState));

		scattered = Ray(hitRecord.P, reflected);
		attenuation = mAlbedo;

		return (Dot(scattered.Direction(), hitRecord.Normal) > 0);
	}

private:
	Color mAlbedo;
	double mFuzz;
};

#endif
