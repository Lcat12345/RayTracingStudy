#ifndef HITTABLELIST_H
#define HITTABLELIST_H

#include "RtWeekend.h"
#include "Hittable.h"

#include <memory>
#include <vector>

class HittableList : public Hittable
{
public:
	__device__ HittableList(Hittable** list, int count)
		: list(list), count(count) {}

	__device__ bool Hit(const Ray& ray, double tMin, double tMax,
		HitRecord& rec) const override
	{
		HitRecord temp;
		bool hitAnything = false;
		double closest = tMax;

		for (int i = 0; i < count; ++i)
		{
			if (list[i]->Hit(ray, tMin, closest, temp)) {
				hitAnything = true;
				closest = temp.T;
				rec = temp;
			}
		}

		return hitAnything;
	}


private:
	Hittable** list;
	int count;
};

#endif