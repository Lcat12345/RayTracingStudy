#include "cuda_runtime.h"
#include "device_launch_parameters.h"

#include "RtWeekend.h"

// #include "Camera.h"
// #include "Hittable.h"
// #include "HittableList.h"
// #include "Material.h"
// #include "Sphere.h"

#include "Ray.h"
#include "Color.h"
#include "Vec3.h"

#include <stdio.h>
#include <iostream>
#include <cstdlib>
#include <fstream>

inline void checkCuda(cudaError_t result, const char* func, const char* file,
	int line)
{
	if (result != cudaSuccess)
	{
		std::cerr << "CUDA error = " << static_cast<unsigned int>(result)
			<< " (" << cudaGetErrorString(result) << ") at "
			<< file << ":" << line << " '" << func << "'\n";
		cudaDeviceReset();
		std::exit(99);
	}
}

#define checkCudaErrors(val) checkCuda((val), #val, __FILE__, __LINE__);

__device__ bool HitSphere(const Vec3& center, double radius, const Ray& r)
{
	Vec3 oc = r.Origin() - center;

	double a = Dot(r.Direction(), r.Direction());
	double b = 2 * Dot(oc, r.Direction());
	double c = Dot(oc, oc) - radius * radius;

	double discriminant = b * b - 4.0 * a * c;
	return (discriminant > 0.0);
}

__device__ Color RayColor(const Ray& r)
{
	if (HitSphere(Vec3(0.0, 0.0, -1.0), 0.5, r))
	{
		return Color(1.0, 0.0, 0.0);
	}

	Vec3 unitDirection = UnitVector(r.Direction());
	double t = 0.5 * (unitDirection.Y() + 1.0);

	// 아래(흰색) -> 위(하늘색) 보간
	return (1.0 - t) * Color(1.0, 1.0, 1.0) + t * Color(0.5, 0.7, 1.0);
}

__global__ void render(Color* frameBuffer, int maxX, int maxY,
	Vec3 lowerLeftCorner, Vec3 horizontal, Vec3 vertical, Vec3 origin)
{
	int i = threadIdx.x + blockIdx.x * blockDim.x;
	int j = threadIdx.y + blockIdx.y * blockDim.y;
	if (i >= maxX || j >= maxY) return;

	int pixelIndex = j * maxX  + i;
	// delta u,v
	double u = double(i) / double(maxX);
	double v = double(j) / double(maxY);

	Vec3 direction = lowerLeftCorner + u * horizontal + v * vertical - origin;
	Ray r(origin, direction);

	frameBuffer[pixelIndex] = RayColor(r);
}

int main()
{
	const int imageWidth = 1440;
	const int imageHeight = 720;

	const int blockWidth = 8;
	const int blockHeight = 8;

	dim3 threads(blockWidth, blockHeight);
	dim3 blocks(
		(imageWidth + blockWidth - 1) / blockWidth,
		(imageHeight + blockHeight - 1) / blockHeight
	);

	Color* frameBuffer = nullptr;
	size_t frameBufferSize = size_t(imageWidth) * size_t(imageHeight) * sizeof(Color);
	checkCudaErrors(cudaMallocManaged((void**)&frameBuffer, frameBufferSize));

	render << <blocks, threads >> > (frameBuffer, imageWidth, imageHeight,
		Vec3(-2, -1, -1), Vec3(4, 0, 0), Vec3(0, 2, 0), Vec3(0, 0, 0));
	checkCudaErrors(cudaGetLastError());
	checkCudaErrors(cudaDeviceSynchronize());

	std::ofstream outFile("output.ppm");
	outFile << "P3\n" << imageWidth << " " << imageHeight << "\n255\n";

	for (int j = imageHeight - 1; j >= 0; --j)
	{
		for (int i = 0; i < imageWidth; ++i)
		{
			size_t pixelIndex = size_t(j) * size_t(imageWidth) + size_t(i);
			Color col = frameBuffer[pixelIndex];
			int ir = int(255.99 * col.X());
			int ig = int(255.99 * col.Y());
			int ib = int(255.99 * col.Z());
			outFile << ir << " " << ig << " " << ib << "\n";
		}
	}

    return 0;
}